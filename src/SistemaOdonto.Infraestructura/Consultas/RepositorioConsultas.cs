using Microsoft.Data.SqlClient;
using Microsoft.EntityFrameworkCore;
using SistemaOdonto.Aplicacion;
using SistemaOdonto.Aplicacion.Consultas;
using SistemaOdonto.Dominio;
using SistemaOdonto.Dominio.Agenda;
using SistemaOdonto.Dominio.Cobros;
using SistemaOdonto.Dominio.Consultas;
using SistemaOdonto.Dominio.Usuarios;
using SistemaOdonto.Infraestructura.Datos;

namespace SistemaOdonto.Infraestructura.Consultas;

public sealed class RepositorioConsultas(ContextoOdonto contexto) : IRepositorioConsultas
{
    public Task<bool> ExistePacienteAsync(int idPaciente, CancellationToken ct) =>
        contexto.Pacientes.AnyAsync(p => p.IdPaciente == idPaciente, ct);

    public Task<bool> EsOdontologaAsync(int idUsuario, CancellationToken ct) =>
        contexto.Usuarios.AnyAsync(u => u.IdUsuario == idUsuario && u.Rol == Roles.Odontologa && u.Activo, ct);

    public Task<Turno?> TurnoAsync(int idTurno, CancellationToken ct) =>
        contexto.Turnos.SingleOrDefaultAsync(t => t.IdTurno == idTurno, ct);

    public Task<Consulta?> ConsultaAsync(int idPaciente, int idConsulta, CancellationToken ct) =>
        Completas().SingleOrDefaultAsync(c => c.IdPaciente == idPaciente && c.IdConsulta == idConsulta, ct);

    public async Task<IReadOnlyList<Consulta>> HistoriaAsync(int idPaciente, CancellationToken ct) =>
        await Completas().AsNoTracking().Where(c => c.IdPaciente == idPaciente)
            .OrderByDescending(c => c.FechaHoraConsulta).ThenByDescending(c => c.IdConsulta)
            .AsSplitQuery().ToListAsync(ct);

    public async Task<IReadOnlyList<Cargo>> CargosDeConsultasAsync(int idPaciente, CancellationToken ct) =>
        await contexto.Cargos.AsNoTracking()
            .Where(c => c.IdPaciente == idPaciente && c.IdConsulta != null && c.Estado == EstadosCobro.Activo)
            .ToListAsync(ct);

    public async Task<IReadOnlyDictionary<int, string>> NombresDeUsuariasAsync(IEnumerable<int> ids, CancellationToken ct)
    {
        var lista = ids.ToList();
        return await contexto.Usuarios.Where(u => lista.Contains(u.IdUsuario)).ToDictionaryAsync(u => u.IdUsuario, u => u.Nombre, ct);
    }

    public async Task<IReadOnlyList<ConsultaSinCobrar>> SinCobrarAsync(CancellationToken ct)
    {
        var filas = await (
            from c in contexto.Consultas.AsNoTracking().Include(c => c.Trabajos)
            join p in contexto.Pacientes on c.IdPaciente equals p.IdPaciente
            where !c.SinCargo && !contexto.Cargos.Any(g => g.IdConsulta == c.IdConsulta && g.Estado == EstadosCobro.Activo)
            orderby c.FechaHoraConsulta
            select new { Consulta = c, Paciente = p.Apellido + ", " + p.Nombre }
        ).AsSplitQuery().ToListAsync(ct);

        return filas.Select(f => new ConsultaSinCobrar(f.Consulta.IdConsulta, f.Consulta.IdPaciente, f.Paciente,
            f.Consulta.FechaHoraConsulta, f.Consulta.ConceptoParaCargo())).ToList();
    }

    public void Agregar(Consulta consulta) => contexto.Consultas.Add(consulta);

    public void Agregar(Cargo cargo) => contexto.Cargos.Add(cargo);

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

    private IQueryable<Consulta> Completas() =>
        contexto.Consultas.Include(c => c.Trabajos).Include(c => c.Aclaraciones);

    /// <summary>Rechazos de la base (migraciones 05 y 13) en palabras de la pantalla.</summary>
    private static Exception? Traducir(SqlException e) => e.Number switch
    {
        50016 => new ErrorDeValidacion("idOdontologa", "La consulta tiene que quedar a nombre de una odontóloga."),
        50017 => new Conflicto("idTurno", "El turno está cancelado."),
        50023 or 50024 => new Conflicto("consulta", "La consulta es de un día anterior: no se modifica. Agregá una aclaración."),
        2601 or 2627 => new Conflicto("idTurno", "Ese turno ya tiene su consulta. Actualizá la pantalla."),
        547 => new ErrorDeValidacion("idTurno", "El turno no es de este paciente."),
        _ => null,
    };
}
