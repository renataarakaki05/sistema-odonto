namespace SistemaOdonto.Dominio.Cobros;

public static class EstadosCobro
{
    public const string Activo = "Activo";
    public const string Anulado = "Anulado";
}

public static class MetodosPago
{
    public const string Efectivo = "Efectivo";
    public const string Transferencia = "Transferencia";

    public static readonly IReadOnlyList<string> Todos = [Efectivo, Transferencia];
}

public static class MediosContacto
{
    public static readonly IReadOnlyList<string> Todos = ["Telefono", "Email", "Presencial", "Otro"];
}

/// <summary>Validaciones comunes de importes y motivos.</summary>
internal static class Reglas
{
    public const decimal ImporteMaximo = 99_999_999.99m;

    public static bool ImporteInvalido(decimal importe) =>
        importe <= 0 || importe > ImporteMaximo || decimal.Round(importe, 2) != importe;

    public static string Motivo(string? motivo)
    {
        var texto = motivo?.Trim() ?? "";
        new Validador()
            .Si(texto.Length == 0, "motivo", "Indicá el motivo de la anulación.")
            .Si(texto.Length > 500, "motivo", "El motivo no puede superar los 500 caracteres.")
            .Lanzar();
        return texto;
    }
}

/// <summary>
/// Lo que el paciente debe por una prestación (consulta, cuota de ortodoncia, brackets...).
/// No se borra: si se cargó mal, se anula con motivo. La deuda vence a los 3 días de la fecha del cargo.
/// </summary>
public class Cargo
{
    public int IdCargo { get; private set; }
    public int IdPaciente { get; private set; }
    public int? IdConsulta { get; private set; }
    public int? IdTarifa { get; private set; }
    public int IdUsuarioCreador { get; private set; }
    public string Descripcion { get; private set; } = "";
    public decimal Importe { get; private set; }
    public DateTime FechaCargo { get; private set; }
    public string Estado { get; private set; } = EstadosCobro.Activo;
    public string? MotivoAnulacion { get; private set; }

    private Cargo() { } // EF Core

    public static Cargo Crear(int idPaciente, string descripcion, decimal importe, DateTime fecha, int idUsuario, int? idConsulta = null)
    {
        var texto = descripcion?.Trim() ?? "";
        new Validador()
            .Si(texto.Length == 0, "descripcion", "Indicá qué se cobra.")
            .Si(texto.Length > 250, "descripcion", "La descripción no puede superar los 250 caracteres.")
            .Si(Reglas.ImporteInvalido(importe), "importe", "El importe tiene que ser mayor a cero, con hasta 2 decimales.")
            .Lanzar();

        return new Cargo
        {
            IdPaciente = idPaciente,
            Descripcion = texto,
            Importe = importe,
            FechaCargo = fecha,
            IdUsuarioCreador = idUsuario,
            IdConsulta = idConsulta,
        };
    }

    public bool Activo => Estado == EstadosCobro.Activo;

    /// <summary>Anula el cargo. Los pagos aplicados tienen que haberse desaplicado antes.</summary>
    public void Anular(string motivo)
    {
        if (!Activo) throw new ErrorDeValidacion("estado", "El cargo ya estaba anulado.");
        MotivoAnulacion = Reglas.Motivo(motivo);
        Estado = EstadosCobro.Anulado;
    }
}

/// <summary>Plata que entregó el paciente. Se reparte a mano entre sus cargos; lo que no se aplica queda a favor.</summary>
public class Pago
{
    private readonly List<PagoCargo> _aplicaciones = [];

    public int IdPago { get; private set; }
    public int IdPaciente { get; private set; }
    public int IdUsuario { get; private set; }
    public DateTime FechaHoraPago { get; private set; }
    public decimal Importe { get; private set; }
    public string MetodoPago { get; private set; } = "";
    public string? Observaciones { get; private set; }
    public string? NumeroFactura { get; private set; }
    public DateOnly? FechaFactura { get; private set; }
    public string Estado { get; private set; } = EstadosCobro.Activo;
    public string? MotivoAnulacion { get; private set; }
    public IReadOnlyList<PagoCargo> Aplicaciones => _aplicaciones;

    private Pago() { } // EF Core

    public static Pago Crear(int idPaciente, decimal importe, string metodo, string? observaciones, int idUsuario, DateTime ahora)
    {
        var texto = string.IsNullOrWhiteSpace(observaciones) ? null : observaciones.Trim();
        new Validador()
            .Si(Reglas.ImporteInvalido(importe), "importe", "El importe tiene que ser mayor a cero, con hasta 2 decimales.")
            .Si(!MetodosPago.Todos.Contains(metodo), "metodoPago", "Elegí efectivo o transferencia.")
            .Si(texto?.Length > 500, "observaciones", "Las observaciones no pueden superar los 500 caracteres.")
            .Lanzar();

        return new Pago
        {
            IdPaciente = idPaciente,
            Importe = importe,
            MetodoPago = metodo,
            Observaciones = texto,
            IdUsuario = idUsuario,
            FechaHoraPago = ahora,
        };
    }

    public bool Activo => Estado == EstadosCobro.Activo;
    public decimal Aplicado => _aplicaciones.Sum(a => a.ImporteAplicado);
    public decimal SinAplicar => Activo ? Importe - Aplicado : 0;

    /// <summary>
    /// Destina parte del pago a un cargo. <paramref name="saldoCargo"/> es lo que todavía se debe de
    /// ese cargo; la base lo vuelve a controlar al guardar.
    /// </summary>
    public void Aplicar(Cargo cargo, decimal importe, decimal saldoCargo)
    {
        if (!Activo) throw new ErrorDeValidacion("aplicaciones", "El pago está anulado.");
        if (cargo.IdPaciente != IdPaciente) throw new ErrorDeValidacion("aplicaciones", "El cargo es de otro paciente.");
        if (!cargo.Activo) throw new ErrorDeValidacion("aplicaciones", $"El cargo \"{cargo.Descripcion}\" está anulado.");
        if (Reglas.ImporteInvalido(importe))
            throw new ErrorDeValidacion("aplicaciones", "Cada importe aplicado tiene que ser mayor a cero, con hasta 2 decimales.");
        if (importe > saldoCargo)
            throw new ErrorDeValidacion("aplicaciones", $"Al cargo \"{cargo.Descripcion}\" le quedan {saldoCargo:N2} por pagar.");
        if (importe > SinAplicar)
            throw new ErrorDeValidacion("aplicaciones", "Se aplica más plata de la que tiene el pago.");

        // Una sola fila por pago y cargo (UQ_PagoCargo): si ya había, se suma.
        var existente = _aplicaciones.SingleOrDefault(a => a.IdCargo == cargo.IdCargo && a.IdCargo != 0);
        if (existente is not null) existente.Sumar(importe);
        else _aplicaciones.Add(new PagoCargo(this, cargo, importe));
    }

    public PagoCargo Desaplicar(int idPagoCargo)
    {
        var aplicacion = _aplicaciones.SingleOrDefault(a => a.IdPagoCargo == idPagoCargo)
            ?? throw new ErrorDeValidacion("aplicaciones", "Esa aplicación no es de este pago.");
        _aplicaciones.Remove(aplicacion);
        return aplicacion;
    }

    /// <summary>Anula el pago. Las aplicaciones se quitan antes (los cargos vuelven a deberse).</summary>
    public void Anular(string motivo)
    {
        if (!Activo) throw new ErrorDeValidacion("estado", "El pago ya estaba anulado.");
        if (_aplicaciones.Count > 0) throw new ErrorDeValidacion("estado", "Primero hay que desaplicar el pago de sus cargos.");
        MotivoAnulacion = Reglas.Motivo(motivo);
        Estado = EstadosCobro.Anulado;
    }

    /// <summary>Número y fecha de la factura de ARCA (obligatoria para las transferencias).</summary>
    public void RegistrarFactura(string numero, DateOnly fecha, DateOnly hoy)
    {
        var texto = numero?.Trim() ?? "";
        new Validador()
            .Si(!Activo, "numeroFactura", "El pago está anulado.")
            .Si(texto.Length == 0, "numeroFactura", "Indicá el número de factura.")
            .Si(texto.Length > 20, "numeroFactura", "El número de factura no puede superar los 20 caracteres.")
            .Si(fecha > hoy, "fechaFactura", "La fecha de la factura no puede ser futura.")
            .Lanzar();
        NumeroFactura = texto;
        FechaFactura = fecha;
    }
}

/// <summary>Parte de un pago destinada a un cargo.</summary>
public class PagoCargo
{
    public int IdPagoCargo { get; private set; }
    public int IdPago { get; private set; }
    public int IdCargo { get; private set; }
    public decimal ImporteAplicado { get; private set; }
    public Cargo? Cargo { get; private set; }

    private PagoCargo() { } // EF Core

    internal PagoCargo(Pago pago, Cargo cargo, decimal importe)
    {
        IdPago = pago.IdPago;
        IdCargo = cargo.IdCargo;
        Cargo = cargo;
        ImporteAplicado = importe;
    }

    internal void Sumar(decimal importe) => ImporteAplicado += importe;
}

/// <summary>Registro de que se contactó al paciente por una deuda (llamado, mail, en persona).</summary>
public class ContactoDeuda
{
    public int IdContacto { get; private set; }
    public int IdPaciente { get; private set; }
    public int IdUsuario { get; private set; }
    public DateTime FechaHora { get; private set; }
    public string MedioContacto { get; private set; } = "";
    public string? Resultado { get; private set; }
    public string? Observaciones { get; private set; }

    private ContactoDeuda() { } // EF Core

    public static ContactoDeuda Crear(int idPaciente, string medio, string? resultado, string? observaciones, int idUsuario, DateTime ahora)
    {
        var res = string.IsNullOrWhiteSpace(resultado) ? null : resultado.Trim();
        var obs = string.IsNullOrWhiteSpace(observaciones) ? null : observaciones.Trim();
        new Validador()
            .Si(!MediosContacto.Todos.Contains(medio), "medio", "Elegí cómo se lo contactó.")
            .Si(res?.Length > 150, "resultado", "El resultado no puede superar los 150 caracteres.")
            .Si(obs?.Length > 500, "observaciones", "Las observaciones no pueden superar los 500 caracteres.")
            .Lanzar();
        return new ContactoDeuda
        {
            IdPaciente = idPaciente, MedioContacto = medio, Resultado = res, Observaciones = obs,
            IdUsuario = idUsuario, FechaHora = ahora,
        };
    }
}
