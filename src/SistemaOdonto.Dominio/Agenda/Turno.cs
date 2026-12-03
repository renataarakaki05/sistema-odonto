namespace SistemaOdonto.Dominio.Agenda;

public static class EstadosTurno
{
    public const string Reservado = "Reservado";
    public const string Cancelado = "Cancelado";
}

public static class EstadosAsistencia
{
    public const string Pendiente = "Pendiente";
    public const string Presente = "Presente";
    public const string Tardanza = "Tardanza";
    public const string Ausente = "Ausente";

    public static readonly IReadOnlyList<string> Todos = [Pendiente, Presente, Tardanza, Ausente];

    public static bool Llego(string estado) => estado is Presente or Tardanza;
}

/// <summary>
/// Turno de un paciente con la odontóloga. Las fechas son hora argentina.
/// La base controla además lo que depende de otros turnos o tablas: superposición (salvo
/// sobreturnos), que caiga dentro de la disponibilidad, deuda vencida y rol de la odontóloga.
/// </summary>
public class Turno
{
    public const int DuracionPorDefecto = 30;
    public const int DuracionMinima = 10;
    public const int DuracionMaxima = 240;

    public int IdTurno { get; private set; }
    public int IdPaciente { get; private set; }
    public int IdOdontologa { get; private set; }
    public DateTime FechaHoraInicio { get; private set; }
    public DateTime FechaHoraFin { get; private set; }
    public string EstadoTurno { get; private set; } = EstadosTurno.Reservado;
    public string EstadoAsistencia { get; private set; } = EstadosAsistencia.Pendiente;
    public DateTime? HoraLlegada { get; private set; }
    public int? IdUsuarioRegistroLlegada { get; private set; }
    public bool? ConsultaRealizada { get; private set; }
    public int? IdUsuarioConfirmaConsulta { get; private set; }
    public DateTime? FechaHoraConfirmacionConsulta { get; private set; }
    /// <summary>Lo marca la base cuando la disponibilidad cambia y el turno queda afuera.</summary>
    public bool TieneConflictoHorario { get; private set; }
    public string? Observaciones { get; private set; }
    public string? MotivoCancelacion { get; private set; }
    public bool EsSobreturno { get; private set; }

    private Turno() { } // EF Core

    public static Turno Crear(int idPaciente, int idOdontologa, DateTime inicio, int duracionMinutos, bool esSobreturno, string? observaciones)
    {
        var texto = string.IsNullOrWhiteSpace(observaciones) ? null : observaciones.Trim();
        var v = new Validador()
            .Si(idPaciente <= 0, "idPaciente", "Elegí el paciente.")
            .Si(idOdontologa <= 0, "idOdontologa", "Elegí la odontóloga.")
            .Si(texto?.Length > 500, "observaciones", "Las observaciones no pueden superar los 500 caracteres.");
        ValidarDuracion(v, duracionMinutos);
        v.Lanzar();

        var desde = SinSegundos(inicio);
        return new Turno
        {
            IdPaciente = idPaciente,
            IdOdontologa = idOdontologa,
            FechaHoraInicio = desde,
            FechaHoraFin = desde.AddMinutes(duracionMinutos),
            EsSobreturno = esSobreturno,
            Observaciones = texto,
        };
    }

    public bool EstaReservado => EstadoTurno == EstadosTurno.Reservado;

    /// <summary>Cambia el horario. Solo antes de que el paciente llegue o falte.</summary>
    public void Reprogramar(DateTime inicio, int duracionMinutos)
    {
        ExigirReservadoSinAsistencia("reprogramar");
        var v = new Validador();
        ValidarDuracion(v, duracionMinutos);
        v.Lanzar();

        FechaHoraInicio = SinSegundos(inicio);
        FechaHoraFin = FechaHoraInicio.AddMinutes(duracionMinutos);
    }

    public void Cancelar(string motivo)
    {
        ExigirReservadoSinAsistencia("cancelar");
        var texto = motivo?.Trim() ?? "";
        new Validador()
            .Si(texto.Length == 0, "motivo", "Indicá el motivo de la cancelación.")
            .Si(texto.Length > 500, "motivo", "El motivo no puede superar los 500 caracteres.")
            .Lanzar();

        EstadoTurno = EstadosTurno.Cancelado;
        MotivoCancelacion = texto;
    }

    /// <summary>
    /// Registra si el paciente llegó (a horario o tarde), faltó, o vuelve a pendiente para
    /// corregir un error. La llegada se registra el mismo día del turno; la falta, una vez
    /// pasada la hora. Después de confirmada la atención ya no se cambia.
    /// </summary>
    public void RegistrarAsistencia(string estado, int idUsuario, DateTime ahora)
    {
        if (!EstaReservado)
            throw new ErrorDeValidacion("estado", "El turno está cancelado.");
        if (ConsultaRealizada == true)
            throw new ErrorDeValidacion("estado", "La atención ya fue confirmada; no se puede cambiar la asistencia.");
        if (!EstadosAsistencia.Todos.Contains(estado))
            throw new ErrorDeValidacion("estado", "Estado de asistencia desconocido.");
        if (EstadosAsistencia.Llego(estado) && DateOnly.FromDateTime(ahora) != DateOnly.FromDateTime(FechaHoraInicio))
            throw new ErrorDeValidacion("estado", "La llegada se registra el día del turno.");
        if (estado == EstadosAsistencia.Ausente && ahora < FechaHoraInicio)
            throw new ErrorDeValidacion("estado", "Todavía no es la hora del turno.");

        if (EstadosAsistencia.Llego(estado))
        {
            // Pasar de "a horario" a "tarde" (o al revés) corrige el estado, no la hora de llegada.
            if (HoraLlegada is null)
            {
                HoraLlegada = SinSegundos(ahora);
                IdUsuarioRegistroLlegada = idUsuario;
            }
        }
        else
        {
            HoraLlegada = null;
            IdUsuarioRegistroLlegada = null;
        }
        EstadoAsistencia = estado;
    }

    /// <summary>La odontóloga (o recepción) confirma que el paciente fue atendido.</summary>
    public void ConfirmarAtencion(int idUsuario, DateTime ahora)
    {
        if (!EstaReservado || !EstadosAsistencia.Llego(EstadoAsistencia))
            throw new ErrorDeValidacion("estado", "Primero hay que registrar la llegada del paciente.");
        if (ConsultaRealizada == true)
            throw new ErrorDeValidacion("estado", "La atención ya estaba confirmada.");

        ConsultaRealizada = true;
        IdUsuarioConfirmaConsulta = idUsuario;
        FechaHoraConfirmacionConsulta = ahora;
    }

    private void ExigirReservadoSinAsistencia(string accion)
    {
        if (!EstaReservado)
            throw new ErrorDeValidacion("estado", "El turno ya estaba cancelado.");
        if (EstadoAsistencia != EstadosAsistencia.Pendiente)
            throw new ErrorDeValidacion("estado", $"No se puede {accion} un turno con la asistencia ya registrada.");
    }

    private static void ValidarDuracion(Validador v, int minutos) =>
        v.Si(minutos is < DuracionMinima or > DuracionMaxima, "duracionMinutos",
            $"La duración tiene que estar entre {DuracionMinima} y {DuracionMaxima} minutos.");

    internal static DateTime SinSegundos(DateTime fecha) =>
        new(fecha.Year, fecha.Month, fecha.Day, fecha.Hour, fecha.Minute, 0, DateTimeKind.Unspecified);
}
