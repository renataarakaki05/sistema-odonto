namespace SistemaOdonto.Dominio.Agenda;

public static class EstadosDisponibilidad
{
    public const string Disponible = "Disponible";
    public const string Bloqueada = "Bloqueada";

    public static readonly IReadOnlyList<string> Todos = [Disponible, Bloqueada];
}

/// <summary>
/// Horario en que la odontóloga atiende (Disponible) o en que no se dan turnos aunque caiga
/// dentro de uno disponible (Bloqueada: vacaciones, un trámite). Un turno tiene que entrar
/// completo en un horario disponible y no tocar ninguno bloqueado.
/// </summary>
public class Disponibilidad
{
    public int IdDisponibilidad { get; private set; }
    public int IdOdontologa { get; private set; }
    public int IdUsuarioCreador { get; private set; }
    public DateTime FechaHoraInicio { get; private set; }
    public DateTime FechaHoraFin { get; private set; }
    public string Estado { get; private set; } = EstadosDisponibilidad.Disponible;

    private Disponibilidad() { } // EF Core

    public static Disponibilidad Crear(int idOdontologa, int idUsuarioCreador, DateTime inicio, DateTime fin, string estado)
    {
        var desde = Turno.SinSegundos(inicio);
        var hasta = Turno.SinSegundos(fin);
        new Validador()
            .Si(idOdontologa <= 0, "idOdontologa", "Elegí la odontóloga.")
            .Si(!EstadosDisponibilidad.Todos.Contains(estado), "estado", "Estado desconocido.")
            .Si(hasta <= desde, "hasta", "La hora de fin tiene que ser posterior a la de inicio.")
            .Si(hasta - desde > TimeSpan.FromHours(24), "hasta", "Un horario no puede durar más de un día.")
            .Lanzar();

        return new Disponibilidad
        {
            IdOdontologa = idOdontologa,
            IdUsuarioCreador = idUsuarioCreador,
            FechaHoraInicio = desde,
            FechaHoraFin = hasta,
            Estado = estado,
        };
    }

    public bool SeSuperponeCon(DateTime inicio, DateTime fin) => FechaHoraInicio < fin && FechaHoraFin > inicio;
}
