using SistemaOdonto.Dominio;
using SistemaOdonto.Dominio.Agenda;

namespace SistemaOdonto.Aplicacion.Agenda;

public sealed record OdontologaDto(int Id, string Nombre);

public sealed record DisponibilidadDto(int Id, int IdOdontologa, DateTime Inicio, DateTime Fin, string Estado);

public sealed record TurnoDto(
    int Id, int IdPaciente, string Paciente, string? Telefono, int IdOdontologa,
    DateTime Inicio, DateTime Fin, string EstadoTurno, string EstadoAsistencia, DateTime? HoraLlegada,
    bool AtencionConfirmada, bool EsSobreturno, bool TieneConflictoHorario,
    string? Observaciones, string? MotivoCancelacion, int CantidadAlertas, bool DeudaVencida, int? IdConsulta);

public sealed record AgendaDto(DateOnly Desde, DateOnly Hasta, IReadOnlyList<DisponibilidadDto> Disponibilidades, IReadOnlyList<TurnoDto> Turnos);

/// <summary>Habilita (o bloquea) un horario un día, y opcionalmente lo repite las semanas siguientes.</summary>
public sealed record SolicitudDisponibilidad(int IdOdontologa, DateOnly Fecha, TimeOnly Desde, TimeOnly Hasta, string Estado, int Semanas = 1);

public sealed record SolicitudTurno(int IdPaciente, int IdOdontologa, DateTime Inicio, int DuracionMinutos = Turno.DuracionPorDefecto, bool EsSobreturno = false, string? Observaciones = null);

public sealed record SolicitudHorario(DateTime Inicio, int DuracionMinutos);

public interface IRepositorioAgenda
{
    Task<IReadOnlyList<OdontologaDto>> OdontologasAsync(CancellationToken ct);
    Task<IReadOnlyList<DisponibilidadDto>> DisponibilidadesAsync(DateTime desde, DateTime hasta, CancellationToken ct);
    Task<IReadOnlyList<Disponibilidad>> DisponibilidadesDeAsync(int idOdontologa, DateTime desde, DateTime hasta, CancellationToken ct);
    Task<IReadOnlyList<TurnoDto>> TurnosAsync(DateTime desde, DateTime hasta, int? idTurno, CancellationToken ct);
    Task<Turno?> TurnoAsync(int idTurno, CancellationToken ct);
    Task<Disponibilidad?> DisponibilidadAsync(int idDisponibilidad, CancellationToken ct);
    Task<bool> ExistePacienteAsync(int idPaciente, CancellationToken ct);
    void Agregar(Turno turno);
    void Agregar(IEnumerable<Disponibilidad> disponibilidades);
    void Quitar(Disponibilidad disponibilidad);
    /// <summary>Guarda y traduce los rechazos de la base (superposición, fuera de horario, deuda) a errores de negocio.</summary>
    Task GuardarAsync(CancellationToken ct);
}

public sealed class ServicioAgenda(IRepositorioAgenda agenda, IUsuarioActual usuaria, TimeProvider reloj)
{
    public const int MaximoDias = 42;
    public const int MaximoSemanas = 26;

    public Task<IReadOnlyList<OdontologaDto>> OdontologasAsync(CancellationToken ct) => agenda.OdontologasAsync(ct);

    /// <summary>Turnos (también los cancelados) y horarios entre dos fechas, ambas incluidas.</summary>
    public async Task<AgendaDto> ObtenerAsync(DateOnly desde, DateOnly hasta, CancellationToken ct)
    {
        new Validador()
            .Si(hasta < desde, "hasta", "La fecha final es anterior a la inicial.")
            .Si(hasta.DayNumber - desde.DayNumber >= MaximoDias, "hasta", $"Se pueden pedir hasta {MaximoDias} días.")
            .Lanzar();

        var (inicio, fin) = (Inicio(desde), Inicio(hasta.AddDays(1)));
        return new AgendaDto(desde, hasta,
            await agenda.DisponibilidadesAsync(inicio, fin, ct),
            await agenda.TurnosAsync(inicio, fin, null, ct));
    }

    public async Task<TurnoDto> ObtenerTurnoAsync(int idTurno, CancellationToken ct) =>
        (await agenda.TurnosAsync(DateTime.MinValue, DateTime.MaxValue, idTurno, ct)).SingleOrDefault()
        ?? throw new NoEncontrado("No existe ese turno.");

    public async Task<IReadOnlyList<int>> CrearDisponibilidadAsync(SolicitudDisponibilidad s, CancellationToken ct)
    {
        new Validador()
            .Si(s.Semanas is < 1 or > MaximoSemanas, "semanas", $"Se puede repetir entre 1 y {MaximoSemanas} semanas.")
            .Si(s.Hasta <= s.Desde, "hasta", "La hora de fin tiene que ser posterior a la de inicio.")
            .Lanzar();

        var nuevas = Enumerable.Range(0, s.Semanas)
            .Select(semana => s.Fecha.AddDays(7 * semana))
            .Select(dia => Disponibilidad.Crear(s.IdOdontologa, usuaria.IdUsuario,
                dia.ToDateTime(s.Desde), dia.ToDateTime(s.Hasta), s.Estado))
            .ToList();

        // Dos horarios disponibles superpuestos confundirían la agenda (un turno tiene que entrar
        // entero en uno solo). Los bloqueos sí pueden pisar lo que sea.
        if (s.Estado == EstadosDisponibilidad.Disponible)
        {
            var existentes = await agenda.DisponibilidadesDeAsync(s.IdOdontologa, nuevas[0].FechaHoraInicio, nuevas[^1].FechaHoraFin, ct);
            var choque = nuevas.FirstOrDefault(n => existentes.Any(e =>
                e.Estado == EstadosDisponibilidad.Disponible && e.SeSuperponeCon(n.FechaHoraInicio, n.FechaHoraFin)));
            if (choque is not null)
                throw new Conflicto("desde", $"El {choque.FechaHoraInicio:dd/MM} ya tiene un horario disponible que se superpone.");
        }

        agenda.Agregar(nuevas);
        await agenda.GuardarAsync(ct);
        return nuevas.Select(n => n.IdDisponibilidad).ToList();
    }

    /// <summary>
    /// Borra un horario. Si quedan turnos afuera, la base los marca en conflicto y avisa a recepción.
    /// </summary>
    public async Task EliminarDisponibilidadAsync(int idDisponibilidad, CancellationToken ct)
    {
        var disponibilidad = await agenda.DisponibilidadAsync(idDisponibilidad, ct) ?? throw new NoEncontrado("No existe ese horario.");
        agenda.Quitar(disponibilidad);
        await agenda.GuardarAsync(ct);
    }

    public async Task<int> CrearTurnoAsync(SolicitudTurno s, CancellationToken ct)
    {
        var turno = Turno.Crear(s.IdPaciente, s.IdOdontologa, s.Inicio, s.DuracionMinutos, s.EsSobreturno, s.Observaciones);
        if (!await agenda.ExistePacienteAsync(s.IdPaciente, ct))
            throw new ErrorDeValidacion("idPaciente", "No existe ese paciente.");
        ValidarQueNoSeaPasado(turno.FechaHoraInicio);

        agenda.Agregar(turno);
        await agenda.GuardarAsync(ct);
        return turno.IdTurno;
    }

    public Task ReprogramarAsync(int idTurno, SolicitudHorario s, CancellationToken ct) =>
        Modificar(idTurno, t =>
        {
            ValidarQueNoSeaPasado(s.Inicio);
            t.Reprogramar(s.Inicio, s.DuracionMinutos);
        }, ct);

    public Task CancelarAsync(int idTurno, string motivo, CancellationToken ct) =>
        Modificar(idTurno, t => t.Cancelar(motivo), ct);

    public Task RegistrarAsistenciaAsync(int idTurno, string estado, CancellationToken ct) =>
        Modificar(idTurno, t => t.RegistrarAsistencia(estado, usuaria.IdUsuario, HoraArgentina.Ahora(reloj)), ct);

    public Task ConfirmarAtencionAsync(int idTurno, CancellationToken ct) =>
        Modificar(idTurno, t => t.ConfirmarAtencion(usuaria.IdUsuario, HoraArgentina.Ahora(reloj)), ct);

    private async Task Modificar(int idTurno, Action<Turno> cambio, CancellationToken ct)
    {
        var turno = await agenda.TurnoAsync(idTurno, ct) ?? throw new NoEncontrado("No existe ese turno.");
        cambio(turno);
        await agenda.GuardarAsync(ct);
    }

    // Se permite el mismo día aunque la hora ya haya pasado: un paciente que llegó sin turno se
    // anota igual. Días anteriores, no (sería un error de tipeo).
    private void ValidarQueNoSeaPasado(DateTime inicio)
    {
        if (DateOnly.FromDateTime(inicio) < HoraArgentina.Hoy(reloj))
            throw new ErrorDeValidacion("inicio", "No se pueden dar turnos en días pasados.");
    }

    private static DateTime Inicio(DateOnly dia) => dia.ToDateTime(TimeOnly.MinValue);
}
