using Microsoft.Data.SqlClient;
using Microsoft.EntityFrameworkCore;
using SistemaOdonto.Aplicacion;
using SistemaOdonto.Aplicacion.Agenda;
using SistemaOdonto.Dominio;
using SistemaOdonto.Dominio.Agenda;
using SistemaOdonto.Dominio.Usuarios;
using SistemaOdonto.Infraestructura.Datos;

namespace SistemaOdonto.Infraestructura.Agenda;

public sealed class RepositorioAgenda(ContextoOdonto contexto) : IRepositorioAgenda
{
    public async Task<IReadOnlyList<OdontologaDto>> OdontologasAsync(CancellationToken ct) =>
        await contexto.Usuarios.AsNoTracking()
            .Where(u => u.Rol == Roles.Odontologa && u.Activo)
            .OrderBy(u => u.Nombre)
            .Select(u => new OdontologaDto(u.IdUsuario, u.Nombre))
            .ToListAsync(ct);

    public async Task<IReadOnlyList<DisponibilidadDto>> DisponibilidadesAsync(DateTime desde, DateTime hasta, CancellationToken ct) =>
        await contexto.Disponibilidades.AsNoTracking()
            .Where(d => d.FechaHoraInicio < hasta && d.FechaHoraFin > desde)
            .OrderBy(d => d.FechaHoraInicio)
            .Select(d => new DisponibilidadDto(d.IdDisponibilidad, d.IdOdontologa, d.FechaHoraInicio, d.FechaHoraFin, d.Estado))
            .ToListAsync(ct);

    public async Task<IReadOnlyList<Disponibilidad>> DisponibilidadesDeAsync(int idOdontologa, DateTime desde, DateTime hasta, CancellationToken ct) =>
        await contexto.Disponibilidades.AsNoTracking()
            .Where(d => d.IdOdontologa == idOdontologa && d.FechaHoraInicio < hasta && d.FechaHoraFin > desde)
            .ToListAsync(ct);

    public async Task<IReadOnlyList<TurnoDto>> TurnosAsync(DateTime desde, DateTime hasta, int? idTurno, CancellationToken ct)
    {
        var turnos = contexto.Turnos.AsNoTracking();
        turnos = idTurno is { } id
            ? turnos.Where(t => t.IdTurno == id)
            : turnos.Where(t => t.FechaHoraInicio < hasta && t.FechaHoraFin > desde);

        return await (
            from t in turnos
            join p in contexto.Pacientes on t.IdPaciente equals p.IdPaciente
            orderby t.FechaHoraInicio, t.EsSobreturno, t.IdTurno
            select new TurnoDto(
                t.IdTurno, t.IdPaciente, p.Apellido + ", " + p.Nombre, p.Telefono, t.IdOdontologa,
                t.FechaHoraInicio, t.FechaHoraFin, t.EstadoTurno, t.EstadoAsistencia, t.HoraLlegada,
                t.ConsultaRealizada == true, t.EsSobreturno, t.TieneConflictoHorario,
                t.Observaciones, t.MotivoCancelacion,
                p.Antecedentes.Count(a => a.FechaBaja == null && a.EsAlerta),
                contexto.AlertasDeuda.Any(a => a.IdPaciente == p.IdPaciente),
                contexto.Consultas.Where(c => c.IdTurno == t.IdTurno).Select(c => (int?)c.IdConsulta).FirstOrDefault())
        ).ToListAsync(ct);
    }

    public Task<Turno?> TurnoAsync(int idTurno, CancellationToken ct) =>
        contexto.Turnos.SingleOrDefaultAsync(t => t.IdTurno == idTurno, ct);

    public Task<Disponibilidad?> DisponibilidadAsync(int idDisponibilidad, CancellationToken ct) =>
        contexto.Disponibilidades.SingleOrDefaultAsync(d => d.IdDisponibilidad == idDisponibilidad, ct);

    public Task<bool> ExistePacienteAsync(int idPaciente, CancellationToken ct) =>
        contexto.Pacientes.AnyAsync(p => p.IdPaciente == idPaciente, ct);

    public void Agregar(Turno turno) => contexto.Turnos.Add(turno);

    public void Agregar(IEnumerable<Disponibilidad> disponibilidades) => contexto.Disponibilidades.AddRange(disponibilidades);

    public void Quitar(Disponibilidad disponibilidad) => contexto.Disponibilidades.Remove(disponibilidad);

    public async Task GuardarAsync(CancellationToken ct)
    {
        try
        {
            await contexto.SaveChangesAsync(ct);
        }
        catch (DbUpdateException e) when (e.InnerException is SqlException sql && Traducir(sql) is { } error)
        {
            contexto.ChangeTracker.Clear();
            throw error;
        }
    }

    /// <summary>
    /// Las reglas que cruzan turnos (superposición, horario, deuda) las decide la base dentro de la
    /// misma transacción, así dos recepcionistas no pueden dar el mismo horario a la vez. Acá se
    /// pasan a mensajes para la pantalla.
    /// </summary>
    private static Exception? Traducir(SqlException e) => e.Number switch
    {
        50004 => new Conflicto("inicio", "Ya hay un turno en ese horario. Si es un sobreturno, marcalo como tal."),
        50005 => new Conflicto("inicio", "Ese horario está fuera de la atención de la odontóloga o está bloqueado."),
        50019 => new Conflicto("idPaciente", "El paciente tiene una deuda vencida (más de 3 días). No se le pueden dar turnos hasta que la cancele."),
        50011 => new ErrorDeValidacion("idOdontologa", "Los turnos y horarios solo se asignan a una odontóloga."),
        50008 => new ErrorDeValidacion("motivo", "Indicá el motivo de la cancelación."),
        547 => new ErrorDeValidacion("idOdontologa", "La odontóloga o el paciente no existen."),
        _ => null,
    };
}
