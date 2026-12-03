using Microsoft.Data.SqlClient;
using Microsoft.EntityFrameworkCore;
using SistemaOdonto.Aplicacion;
using SistemaOdonto.Aplicacion.Cobros;
using SistemaOdonto.Dominio;
using SistemaOdonto.Dominio.Cobros;
using SistemaOdonto.Infraestructura.Datos;

namespace SistemaOdonto.Infraestructura.Cobros;

public sealed class RepositorioCobros(ContextoOdonto contexto) : IRepositorioCobros
{
    public Task<string?> NombrePacienteAsync(int idPaciente, CancellationToken ct) =>
        contexto.Pacientes.Where(p => p.IdPaciente == idPaciente).Select(p => p.Apellido + ", " + p.Nombre).SingleOrDefaultAsync(ct);

    public async Task<IReadOnlyList<Cargo>> CargosAsync(int idPaciente, CancellationToken ct) =>
        await contexto.Cargos.Where(c => c.IdPaciente == idPaciente)
            .OrderByDescending(c => c.FechaCargo).ThenByDescending(c => c.IdCargo).ToListAsync(ct);

    public async Task<IReadOnlyList<Pago>> PagosAsync(int idPaciente, CancellationToken ct) =>
        await contexto.Pagos.Include(p => p.Aplicaciones).Where(p => p.IdPaciente == idPaciente)
            .OrderByDescending(p => p.FechaHoraPago).ThenByDescending(p => p.IdPago).ToListAsync(ct);

    public async Task<IReadOnlyList<ContactoDeuda>> ContactosAsync(int idPaciente, CancellationToken ct) =>
        await contexto.ContactosDeuda.AsNoTracking().Where(c => c.IdPaciente == idPaciente)
            .OrderByDescending(c => c.FechaHora).ToListAsync(ct);

    public async Task<IReadOnlyDictionary<int, SaldoCargo>> SaldosAsync(int idPaciente, CancellationToken ct) =>
        await contexto.SaldosCargo.Where(s => s.IdPaciente == idPaciente)
            .ToDictionaryAsync(s => s.IdCargo, s => new SaldoCargo(s.IdCargo, s.Saldo, s.DiasDesdeCargo), ct);

    public async Task<IReadOnlyDictionary<int, string>> NombresDeUsuariasAsync(IEnumerable<int> ids, CancellationToken ct)
    {
        var lista = ids.ToList();
        return await contexto.Usuarios.Where(u => lista.Contains(u.IdUsuario)).ToDictionaryAsync(u => u.IdUsuario, u => u.Nombre, ct);
    }

    public async Task<IReadOnlyList<Deudor>> DeudoresAsync(CancellationToken ct) =>
        await contexto.Deudas
            .OrderByDescending(d => d.DiasDeudaMasAntigua).ThenBy(d => d.Apellido).ThenBy(d => d.Nombre)
            .Select(d => new Deudor(d.IdPaciente, d.Apellido, d.Nombre, d.Telefono, d.Email, d.DeudaTotal,
                // Las vistas no tienen clave: EF no las compara con null en un LEFT JOIN, así que va como subconsulta.
                contexto.AlertasDeuda.Where(a => a.IdPaciente == d.IdPaciente).Select(a => (decimal?)a.DeudaVencida).FirstOrDefault() ?? 0,
                d.DiasDeudaMasAntigua, d.SaldoAFavor, d.FechaUltimoContacto))
            .ToListAsync(ct);

    public async Task<IReadOnlyList<TransferenciaSinFactura>> TransferenciasSinFacturaAsync(CancellationToken ct) =>
        await contexto.TransferenciasSinFactura.OrderBy(t => t.FechaHoraPago)
            .Select(t => new TransferenciaSinFactura(t.IdPago, t.IdPaciente, t.Apellido + ", " + t.Nombre, t.Email, t.FechaHoraPago, t.Importe))
            .ToListAsync(ct);

    public void Agregar(Cargo cargo) => contexto.Cargos.Add(cargo);
    public void Agregar(Pago pago) => contexto.Pagos.Add(pago);
    public void Agregar(ContactoDeuda contacto) => contexto.ContactosDeuda.Add(contacto);
    public void Quitar(PagoCargo aplicacion) => contexto.Remove(aplicacion);

    public Task GuardarAsync(CancellationToken ct) => Traducir(() => contexto.SaveChangesAsync(ct));

    public Task GuardarEnDosPasosAsync(Action segundoPaso, CancellationToken ct) => Traducir(async () =>
    {
        await using var transaccion = await contexto.Database.BeginTransactionAsync(ct);
        await contexto.SaveChangesAsync(ct);
        segundoPaso();
        await contexto.SaveChangesAsync(ct);
        await transaccion.CommitAsync(ct);
    });

    private async Task Traducir(Func<Task> guardar)
    {
        try
        {
            await guardar();
        }
        catch (DbUpdateException e) when (e.InnerException is SqlException sql && Error(sql) is { } error)
        {
            contexto.ChangeTracker.Clear();
            throw error;
        }
    }

    /// <summary>Rechazos de los triggers de cobros (ver migraciones 03, 09 y 12), en palabras de la pantalla.</summary>
    private static Exception? Error(SqlException e) => e.Number switch
    {
        50001 => new ErrorDeValidacion("aplicaciones", "El pago y el cargo tienen que ser del mismo paciente."),
        50002 => new Conflicto("aplicaciones", "Se aplica más plata de la que tiene el pago."),
        50003 => new Conflicto("aplicaciones", "Se aplica a un cargo más de lo que se debe. Puede que otra persona haya cobrado recién: actualizá la pantalla."),
        50009 => new Conflicto("aplicaciones", "Uno de los cargos está anulado."),
        50010 => new Conflicto("estado", "El cargo tiene pagos aplicados."),
        50020 => new Conflicto("aplicaciones", "El pago está anulado."),
        50021 => new Conflicto("estado", "El pago todavía está aplicado a cargos."),
        50022 => new Conflicto("estado", "Un pago anulado no se reactiva."),
        2627 or 2601 => new Conflicto("aplicaciones", "Ese pago ya estaba aplicado a ese cargo. Actualizá la pantalla."),
        _ => null,
    };
}
