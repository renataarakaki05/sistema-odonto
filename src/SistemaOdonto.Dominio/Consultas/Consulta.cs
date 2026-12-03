using SistemaOdonto.Dominio.Agenda;

namespace SistemaOdonto.Dominio.Consultas;

/// <summary>Lo que se escribe en una consulta. Los trabajos van uno por renglón ("Cambio de arco superior").</summary>
public sealed record DatosConsulta(
    string? Motivo,
    IReadOnlyList<string> Trabajos,
    string? Evolucion,
    DateOnly? ProximoControl,
    string? NotaProximoControl);

/// <summary>
/// Una atención en la historia clínica. Lo escrito se corrige solo el día en que se registró
/// (decisión del cliente); después queda fijo y se agregan aclaraciones. La base lo vuelve a
/// controlar (migración 13). Que se cobre o no es aparte: lo decide recepción en cualquier momento.
/// </summary>
public class Consulta
{
    public const int MaximoTrabajos = 20;

    private readonly List<Procedimiento> _trabajos = [];
    private readonly List<ConsultaAclaracion> _aclaraciones = [];

    public int IdConsulta { get; private set; }
    public int IdPaciente { get; private set; }
    public int IdOdontologa { get; private set; }
    public int? IdTurno { get; private set; }
    public DateTime FechaHoraConsulta { get; private set; }
    public string? Motivo { get; private set; }
    public string? Observaciones { get; private set; }
    public string? EvolucionClinica { get; private set; }
    public DateOnly? FechaProximoControl { get; private set; }
    public string? ObservacionesProximoControl { get; private set; }
    public int IdUsuarioRegistro { get; private set; }
    public DateTime FechaHoraRegistro { get; private set; }
    public bool SinCargo { get; private set; }
    public string? MotivoSinCargo { get; private set; }
    public IReadOnlyList<Procedimiento> Trabajos => _trabajos;
    public IReadOnlyList<ConsultaAclaracion> Aclaraciones => _aclaraciones;

    private Consulta() { } // EF Core

    /// <summary>
    /// Nueva consulta. Si viene de un turno, el paciente tiene que haber llegado; la fecha de la
    /// consulta es la del turno y la odontóloga, la del turno.
    /// </summary>
    public static Consulta Crear(int idPaciente, int idOdontologa, Turno? turno, DatosConsulta datos, int idUsuario, DateTime ahora)
    {
        if (turno is not null)
        {
            if (turno.IdPaciente != idPaciente)
                throw new ErrorDeValidacion("idTurno", "El turno es de otro paciente.");
            if (!turno.EstaReservado)
                throw new ErrorDeValidacion("idTurno", "El turno está cancelado.");
            if (!EstadosAsistencia.Llego(turno.EstadoAsistencia))
                throw new ErrorDeValidacion("idTurno", "Primero hay que registrar la llegada del paciente.");
        }

        var consulta = new Consulta
        {
            IdPaciente = idPaciente,
            IdOdontologa = turno?.IdOdontologa ?? idOdontologa,
            IdTurno = turno?.IdTurno,
            FechaHoraConsulta = turno?.FechaHoraInicio ?? Turno.SinSegundos(ahora),
            IdUsuarioRegistro = idUsuario,
            FechaHoraRegistro = ahora,
        };
        consulta.Escribir(datos);
        return consulta;
    }

    /// <summary>Se puede corregir el mismo día en que se escribió (hora argentina).</summary>
    public bool EsEditable(DateTime ahora) => DateOnly.FromDateTime(FechaHoraRegistro) == DateOnly.FromDateTime(ahora);

    public void Corregir(DatosConsulta datos, DateTime ahora)
    {
        if (!EsEditable(ahora))
            throw new ErrorDeValidacion("consulta", "La consulta es de un día anterior: no se modifica. Agregá una aclaración.");
        Escribir(datos);
    }

    public ConsultaAclaracion Aclarar(string texto, int idUsuario, DateTime ahora)
    {
        var aclaracion = ConsultaAclaracion.Crear(IdConsulta, texto, idUsuario, ahora);
        _aclaraciones.Add(aclaracion);
        return aclaracion;
    }

    /// <summary>Recepción decide que no se cobra (por ejemplo, la cubre la obra social).</summary>
    public void MarcarSinCargo(string motivo, bool tieneCargo)
    {
        var texto = motivo?.Trim() ?? "";
        new Validador()
            .Si(tieneCargo, "sinCargo", "La consulta ya tiene un cargo. Si no corresponde, anulalo desde la cuenta.")
            .Si(texto.Length == 0, "motivo", "Indicá por qué no se cobra (por ejemplo, \"Cubre OSDE\").")
            .Si(texto.Length > 200, "motivo", "El motivo no puede superar los 200 caracteres.")
            .Lanzar();
        SinCargo = true;
        MotivoSinCargo = texto;
    }

    public void DesmarcarSinCargo()
    {
        SinCargo = false;
        MotivoSinCargo = null;
    }

    /// <summary>Concepto sugerido para el cargo: los trabajos hechos, o "Consulta".</summary>
    public string ConceptoParaCargo()
    {
        var texto = _trabajos.Count > 0 ? string.Join(", ", _trabajos.Select(t => t.Descripcion)) : "Consulta";
        return texto.Length <= 250 ? texto : texto[..247] + "...";
    }

    private void Escribir(DatosConsulta d)
    {
        var motivo = Limpiar(d.Motivo);
        var evolucion = Limpiar(d.Evolucion);
        var nota = Limpiar(d.NotaProximoControl);
        var trabajos = (d.Trabajos ?? []).Select(Limpiar).OfType<string>().ToList();

        new Validador()
            .Si(trabajos.Count == 0 && evolucion is null, "evolucion", "Anotá qué se hizo o cómo evoluciona el paciente.")
            .Si(motivo?.Length > 500, "motivo", "El motivo no puede superar los 500 caracteres.")
            .Si(evolucion?.Length > 4000, "evolucion", "La evolución no puede superar los 4000 caracteres.")
            .Si(trabajos.Count > MaximoTrabajos, "trabajos", $"Se pueden anotar hasta {MaximoTrabajos} trabajos.")
            .Si(trabajos.Any(t => t.Length > 300), "trabajos", "Cada trabajo puede tener hasta 300 caracteres.")
            .Si(d.ProximoControl is { } p && p <= DateOnly.FromDateTime(FechaHoraConsulta), "proximoControl",
                "El próximo control tiene que ser posterior a la consulta.")
            .Si(nota?.Length > 500, "notaProximoControl", "La nota del próximo control no puede superar los 500 caracteres.")
            .Si(nota is not null && d.ProximoControl is null, "proximoControl", "Indicá la fecha del próximo control.")
            .Lanzar();

        Motivo = motivo;
        EvolucionClinica = evolucion;
        FechaProximoControl = d.ProximoControl;
        ObservacionesProximoControl = nota;

        // Si los trabajos no cambiaron, no se tocan (cada cambio pasa por el trigger de la base).
        if (_trabajos.Select(t => t.Descripcion).SequenceEqual(trabajos)) return;
        _trabajos.Clear();
        _trabajos.AddRange(trabajos.Select(t => new Procedimiento(t)));
    }

    private static string? Limpiar(string? texto) => string.IsNullOrWhiteSpace(texto) ? null : texto.Trim();
}

/// <summary>Un trabajo hecho en la consulta ("Cementado de brackets superior").</summary>
public class Procedimiento
{
    public int IdProcedimiento { get; private set; }
    public int IdConsulta { get; private set; }
    public string Descripcion { get; private set; } = "";
    public string? Observaciones { get; private set; }

    private Procedimiento() { } // EF Core

    internal Procedimiento(string descripcion) => Descripcion = descripcion;
}

/// <summary>Agregado posterior a una consulta. No se edita ni se borra.</summary>
public class ConsultaAclaracion
{
    public int IdAclaracion { get; private set; }
    public int IdConsulta { get; private set; }
    public int IdUsuario { get; private set; }
    public DateTime FechaHora { get; private set; }
    public string Texto { get; private set; } = "";

    private ConsultaAclaracion() { } // EF Core

    internal static ConsultaAclaracion Crear(int idConsulta, string texto, int idUsuario, DateTime ahora)
    {
        var limpio = texto?.Trim() ?? "";
        new Validador()
            .Si(limpio.Length == 0, "texto", "Escribí la aclaración.")
            .Si(limpio.Length > 1000, "texto", "La aclaración no puede superar los 1000 caracteres.")
            .Lanzar();
        return new ConsultaAclaracion { IdConsulta = idConsulta, Texto = limpio, IdUsuario = idUsuario, FechaHora = ahora };
    }
}
