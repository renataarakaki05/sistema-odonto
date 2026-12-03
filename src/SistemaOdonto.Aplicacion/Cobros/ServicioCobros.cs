using SistemaOdonto.Dominio;
using SistemaOdonto.Dominio.Cobros;

namespace SistemaOdonto.Aplicacion.Cobros;

public sealed record CargoDto(
    int Id, DateTime Fecha, string Descripcion, decimal Importe, decimal Pagado, decimal Saldo,
    bool Vencido, string Estado, string? MotivoAnulacion, string RegistradoPor);

public sealed record AplicacionDto(int Id, int IdCargo, string Cargo, decimal Importe);

public sealed record PagoDto(
    int Id, DateTime Fecha, decimal Importe, string MetodoPago, string? Observaciones, decimal SinAplicar,
    string Estado, string? MotivoAnulacion, string? NumeroFactura, DateOnly? FechaFactura,
    IReadOnlyList<AplicacionDto> Aplicaciones, string RegistradoPor);

public sealed record ContactoDto(DateTime Fecha, string Medio, string? Resultado, string? Observaciones, string RegistradoPor);

public sealed record CuentaPaciente(
    int IdPaciente, string Paciente, decimal Deuda, decimal DeudaVencida, decimal SaldoAFavor,
    IReadOnlyList<CargoDto> Cargos, IReadOnlyList<PagoDto> Pagos, IReadOnlyList<ContactoDto> Contactos);

public sealed record Deudor(
    int IdPaciente, string Apellido, string Nombre, string? Telefono, string? Email,
    decimal Deuda, decimal DeudaVencida, int DiasDeudaMasAntigua, decimal SaldoAFavor, DateTime? UltimoContacto);

public sealed record TransferenciaSinFactura(int IdPago, int IdPaciente, string Paciente, string? Email, DateTime Fecha, decimal Importe);

public sealed record SolicitudCargo(string Descripcion, decimal Importe, DateOnly? Fecha = null);
public sealed record SolicitudAplicacion(int IdCargo, decimal Importe);
public sealed record SolicitudPago(decimal Importe, string MetodoPago, string? Observaciones = null, IReadOnlyList<SolicitudAplicacion>? Aplicaciones = null);
public sealed record SolicitudFactura(string Numero, DateOnly Fecha);
public sealed record SolicitudContacto(string Medio, string? Resultado = null, string? Observaciones = null);

/// <summary>Saldo y antigüedad de un cargo activo, según vw_SaldoCargo.</summary>
public sealed record SaldoCargo(int IdCargo, decimal Saldo, int DiasDesdeCargo);

public interface IRepositorioCobros
{
    Task<string?> NombrePacienteAsync(int idPaciente, CancellationToken ct);
    Task<IReadOnlyList<Cargo>> CargosAsync(int idPaciente, CancellationToken ct);
    Task<IReadOnlyList<Pago>> PagosAsync(int idPaciente, CancellationToken ct);
    Task<IReadOnlyList<ContactoDeuda>> ContactosAsync(int idPaciente, CancellationToken ct);
    Task<IReadOnlyDictionary<int, SaldoCargo>> SaldosAsync(int idPaciente, CancellationToken ct);
    Task<IReadOnlyDictionary<int, string>> NombresDeUsuariasAsync(IEnumerable<int> ids, CancellationToken ct);
    Task<IReadOnlyList<Deudor>> DeudoresAsync(CancellationToken ct);
    Task<IReadOnlyList<TransferenciaSinFactura>> TransferenciasSinFacturaAsync(CancellationToken ct);
    void Agregar(Cargo cargo);
    void Agregar(Pago pago);
    void Agregar(ContactoDeuda contacto);
    void Quitar(PagoCargo aplicacion);
    Task GuardarAsync(CancellationToken ct);
    /// <summary>
    /// Desaplicar y anular van en dos pasos (los triggers exigen que no queden aplicaciones al anular),
    /// pero en una sola transacción: o se hacen los dos o ninguno.
    /// </summary>
    Task GuardarEnDosPasosAsync(Action segundoPaso, CancellationToken ct);
}

/// <summary>
/// Cobros de un paciente: cargos (lo que debe), pagos (lo que entregó) y a qué cargos se aplica cada
/// pago, que elige recepción a mano. Las reglas de importes las vuelve a controlar la base.
/// </summary>
public sealed class ServicioCobros(IRepositorioCobros cobros, IUsuarioActual usuaria, TimeProvider reloj)
{
    public const int DiasDeGracia = 3;

    public async Task<CuentaPaciente> CuentaAsync(int idPaciente, CancellationToken ct)
    {
        var nombre = await cobros.NombrePacienteAsync(idPaciente, ct) ?? throw new NoEncontrado("No existe ese paciente.");
        var cargos = await cobros.CargosAsync(idPaciente, ct);
        var pagos = await cobros.PagosAsync(idPaciente, ct);
        var contactos = await cobros.ContactosAsync(idPaciente, ct);
        var saldos = await cobros.SaldosAsync(idPaciente, ct);
        var nombres = await cobros.NombresDeUsuariasAsync(
            cargos.Select(c => c.IdUsuarioCreador).Concat(pagos.Select(p => p.IdUsuario)).Concat(contactos.Select(c => c.IdUsuario)).Distinct(), ct);
        string Quien(int id) => nombres.GetValueOrDefault(id, "?");
        var descripcion = cargos.ToDictionary(c => c.IdCargo, c => c.Descripcion);

        var cargosDto = cargos.Select(c =>
        {
            var s = saldos.GetValueOrDefault(c.IdCargo);
            var saldo = c.Activo ? s?.Saldo ?? c.Importe : 0;
            return new CargoDto(c.IdCargo, c.FechaCargo, c.Descripcion, c.Importe, c.Activo ? c.Importe - saldo : 0, saldo,
                saldo > 0 && (s?.DiasDesdeCargo ?? 0) > DiasDeGracia, c.Estado, c.MotivoAnulacion, Quien(c.IdUsuarioCreador));
        }).ToList();

        var pagosDto = pagos.Select(p => new PagoDto(
            p.IdPago, p.FechaHoraPago, p.Importe, p.MetodoPago, p.Observaciones, p.SinAplicar, p.Estado, p.MotivoAnulacion,
            p.NumeroFactura, p.FechaFactura,
            p.Aplicaciones.Select(a => new AplicacionDto(a.IdPagoCargo, a.IdCargo, descripcion.GetValueOrDefault(a.IdCargo, "?"), a.ImporteAplicado)).ToList(),
            Quien(p.IdUsuario))).ToList();

        return new CuentaPaciente(
            idPaciente, nombre,
            cargosDto.Sum(c => c.Saldo),
            cargosDto.Where(c => c.Vencido).Sum(c => c.Saldo),
            pagosDto.Sum(p => p.SinAplicar),
            cargosDto, pagosDto,
            contactos.Select(c => new ContactoDto(c.FechaHora, c.MedioContacto, c.Resultado, c.Observaciones, Quien(c.IdUsuario))).ToList());
    }

    public Task<IReadOnlyList<Deudor>> DeudoresAsync(CancellationToken ct) => cobros.DeudoresAsync(ct);

    public Task<IReadOnlyList<TransferenciaSinFactura>> TransferenciasSinFacturaAsync(CancellationToken ct) =>
        cobros.TransferenciasSinFacturaAsync(ct);

    /// <summary>
    /// Nuevo cargo. La fecha puede ser anterior (para pasar deudas de las fichas en papel), nunca futura:
    /// de ella depende cuándo vence.
    /// </summary>
    public async Task<int> CrearCargoAsync(int idPaciente, SolicitudCargo s, CancellationToken ct)
    {
        await ExigirPaciente(idPaciente, ct);
        var ahora = HoraArgentina.Ahora(reloj);
        var hoy = DateOnly.FromDateTime(ahora);
        if (s.Fecha > hoy) throw new ErrorDeValidacion("fecha", "La fecha del cargo no puede ser futura.");
        var fecha = s.Fecha is { } f && f != hoy ? f.ToDateTime(TimeOnly.MinValue) : ahora;

        var cargo = Cargo.Crear(idPaciente, s.Descripcion, s.Importe, fecha, usuaria.IdUsuario);
        cobros.Agregar(cargo);
        await cobros.GuardarAsync(ct);
        return cargo.IdCargo;
    }

    /// <summary>Anula el cargo. Si tenía pagos aplicados, se desaplican y esa plata queda a favor del paciente.</summary>
    public async Task AnularCargoAsync(int idPaciente, int idCargo, string motivo, CancellationToken ct)
    {
        var cargo = (await cobros.CargosAsync(idPaciente, ct)).SingleOrDefault(c => c.IdCargo == idCargo)
            ?? throw new NoEncontrado("No existe ese cargo para este paciente.");
        if (!cargo.Activo) throw new ErrorDeValidacion("estado", "El cargo ya estaba anulado.");
        var texto = motivo; // se valida en Anular, antes de tocar nada
        new Validador().Si(string.IsNullOrWhiteSpace(texto), "motivo", "Indicá el motivo de la anulación.").Lanzar();

        foreach (var pago in await cobros.PagosAsync(idPaciente, ct))
            foreach (var aplicacion in pago.Aplicaciones.Where(a => a.IdCargo == idCargo).ToList())
                cobros.Quitar(pago.Desaplicar(aplicacion.IdPagoCargo));

        await cobros.GuardarEnDosPasosAsync(() => cargo.Anular(texto), ct);
    }

    public async Task<int> RegistrarPagoAsync(int idPaciente, SolicitudPago s, CancellationToken ct)
    {
        await ExigirPaciente(idPaciente, ct);
        var pago = Pago.Crear(idPaciente, s.Importe, s.MetodoPago, s.Observaciones, usuaria.IdUsuario, HoraArgentina.Ahora(reloj));
        await AplicarAsync(pago, idPaciente, s.Aplicaciones ?? [], ct);
        cobros.Agregar(pago);
        await cobros.GuardarAsync(ct);
        return pago.IdPago;
    }

    /// <summary>Aplica a cargos la parte de un pago que había quedado a favor.</summary>
    public async Task AplicarPagoAsync(int idPaciente, int idPago, IReadOnlyList<SolicitudAplicacion> aplicaciones, CancellationToken ct)
    {
        var pago = await BuscarPago(idPaciente, idPago, ct);
        if (aplicaciones.Count == 0) throw new ErrorDeValidacion("aplicaciones", "Elegí al menos un cargo.");
        await AplicarAsync(pago, idPaciente, aplicaciones, ct);
        await cobros.GuardarAsync(ct);
    }

    public async Task DesaplicarAsync(int idPaciente, int idPago, int idPagoCargo, CancellationToken ct)
    {
        var pago = await BuscarPago(idPaciente, idPago, ct);
        cobros.Quitar(pago.Desaplicar(idPagoCargo));
        await cobros.GuardarAsync(ct);
    }

    /// <summary>Anula el pago. Si estaba aplicado, se desaplica: esos cargos vuelven a deberse.</summary>
    public async Task AnularPagoAsync(int idPaciente, int idPago, string motivo, CancellationToken ct)
    {
        var pago = await BuscarPago(idPaciente, idPago, ct);
        if (!pago.Activo) throw new ErrorDeValidacion("estado", "El pago ya estaba anulado.");
        new Validador().Si(string.IsNullOrWhiteSpace(motivo), "motivo", "Indicá el motivo de la anulación.").Lanzar();

        foreach (var aplicacion in pago.Aplicaciones.ToList())
            cobros.Quitar(pago.Desaplicar(aplicacion.IdPagoCargo));
        await cobros.GuardarEnDosPasosAsync(() => pago.Anular(motivo), ct);
    }

    public async Task RegistrarFacturaAsync(int idPaciente, int idPago, SolicitudFactura s, CancellationToken ct)
    {
        var pago = await BuscarPago(idPaciente, idPago, ct);
        pago.RegistrarFactura(s.Numero, s.Fecha, HoraArgentina.Hoy(reloj));
        await cobros.GuardarAsync(ct);
    }

    public async Task RegistrarContactoAsync(int idPaciente, SolicitudContacto s, CancellationToken ct)
    {
        await ExigirPaciente(idPaciente, ct);
        cobros.Agregar(ContactoDeuda.Crear(idPaciente, s.Medio, s.Resultado, s.Observaciones, usuaria.IdUsuario, HoraArgentina.Ahora(reloj)));
        await cobros.GuardarAsync(ct);
    }

    private async Task AplicarAsync(Pago pago, int idPaciente, IReadOnlyList<SolicitudAplicacion> aplicaciones, CancellationToken ct)
    {
        if (aplicaciones.Count == 0) return;
        if (aplicaciones.GroupBy(a => a.IdCargo).Any(g => g.Count() > 1))
            throw new ErrorDeValidacion("aplicaciones", "Cada cargo puede aparecer una sola vez.");

        var cargos = (await cobros.CargosAsync(idPaciente, ct)).ToDictionary(c => c.IdCargo);
        var saldos = await cobros.SaldosAsync(idPaciente, ct);
        foreach (var a in aplicaciones)
        {
            var cargo = cargos.GetValueOrDefault(a.IdCargo)
                ?? throw new ErrorDeValidacion("aplicaciones", "Uno de los cargos no es de este paciente.");
            pago.Aplicar(cargo, a.Importe, saldos.GetValueOrDefault(a.IdCargo)?.Saldo ?? 0);
        }
    }

    private async Task<Pago> BuscarPago(int idPaciente, int idPago, CancellationToken ct) =>
        (await cobros.PagosAsync(idPaciente, ct)).SingleOrDefault(p => p.IdPago == idPago)
        ?? throw new NoEncontrado("No existe ese pago para este paciente.");

    private async Task ExigirPaciente(int idPaciente, CancellationToken ct)
    {
        if (await cobros.NombrePacienteAsync(idPaciente, ct) is null) throw new NoEncontrado("No existe ese paciente.");
    }
}
