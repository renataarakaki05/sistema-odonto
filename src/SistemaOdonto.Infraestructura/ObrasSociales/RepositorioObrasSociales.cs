using Microsoft.Data.SqlClient;
using Microsoft.EntityFrameworkCore;
using SistemaOdonto.Aplicacion;
using SistemaOdonto.Aplicacion.ObrasSociales;
using SistemaOdonto.Dominio.ObrasSociales;
using SistemaOdonto.Infraestructura.Datos;

namespace SistemaOdonto.Infraestructura.ObrasSociales;

public sealed class RepositorioObrasSociales(ContextoOdonto contexto) : IRepositorioObrasSociales
{
    public async Task<IReadOnlyList<ObraSocial>> ListarAsync(CancellationToken ct) =>
        await contexto.ObrasSociales.Include(o => o.Planes).OrderBy(o => o.Nombre).ToListAsync(ct);

    public Task<ObraSocial?> ObtenerAsync(int idObraSocial, CancellationToken ct) =>
        contexto.ObrasSociales.Include(o => o.Planes).SingleOrDefaultAsync(o => o.IdObraSocial == idObraSocial, ct);

    public Task<bool> ExisteNombreAsync(string nombre, int? exceptoId, CancellationToken ct) =>
        // Sin distinguir tildes ni mayúsculas, como la migración que convirtió el texto libre.
        contexto.ObrasSociales.AnyAsync(o => EF.Functions.Collate(o.Nombre, "Modern_Spanish_CI_AI") == nombre && o.IdObraSocial != exceptoId, ct);

    public async Task<IReadOnlyList<Prestacion>> PrestacionesAsync(int idObraSocial, CancellationToken ct) =>
        await contexto.Prestaciones.Where(p => p.IdObraSocial == idObraSocial).OrderBy(p => p.Codigo).ToListAsync(ct);

    public async Task<IReadOnlyList<ListaResumen>> ListasAsync(int idObraSocial, CancellationToken ct) =>
        await contexto.ListasArancel
            .Where(l => l.IdObraSocial == idObraSocial)
            .OrderByDescending(l => l.VigenteDesde)
            .Select(l => new ListaResumen(l.IdLista, l.Nombre, l.VigenteDesde,
                contexto.Usuarios.Where(u => u.IdUsuario == l.IdUsuario).Select(u => u.Nombre).FirstOrDefault() ?? "?",
                l.FechaCarga, l.Aranceles.Count))
            .ToListAsync(ct);

    public Task<ListaArancel?> ObtenerListaAsync(int idObraSocial, int idLista, CancellationToken ct) =>
        contexto.ListasArancel.Include(l => l.Aranceles)
            .SingleOrDefaultAsync(l => l.IdLista == idLista && l.IdObraSocial == idObraSocial, ct);

    public Task<bool> ExisteVigenciaAsync(int idObraSocial, DateOnly vigenteDesde, CancellationToken ct) =>
        contexto.ListasArancel.AnyAsync(l => l.IdObraSocial == idObraSocial && l.VigenteDesde == vigenteDesde, ct);

    public void Agregar(ObraSocial obra) => contexto.ObrasSociales.Add(obra);
    public void Agregar(Prestacion prestacion) => contexto.Prestaciones.Add(prestacion);
    public void Agregar(ListaArancel lista) => contexto.ListasArancel.Add(lista);
    public void Quitar(ListaArancel lista) => contexto.ListasArancel.Remove(lista);

    public async Task GuardarAsync(CancellationToken ct)
    {
        try
        {
            await contexto.SaveChangesAsync(ct);
        }
        catch (DbUpdateException e) when (e.InnerException is SqlException { Number: 2627 or 2601 } sql)
        {
            // Dos usuarias cargando lo mismo a la vez: las restricciones UNIQUE de la base deciden.
            throw sql.Message switch
            {
                var m when m.Contains("UQ_ObraSocial_Nombre") => new Conflicto("nombre", "Ya hay una obra social con ese nombre."),
                var m when m.Contains("UQ_PlanObraSocial_Nombre") => new Conflicto("nombre", "Esa obra social ya tiene un plan con ese nombre."),
                var m when m.Contains("UQ_Prestacion_Codigo") => new Conflicto("codigo", "Ya hay una práctica con ese código."),
                var m when m.Contains("UQ_ListaArancel_Vigencia") => new Conflicto("vigenteDesde", "Ya hay una lista que empieza ese día."),
                _ => new Conflicto("", "Ese dato ya estaba cargado."),
            };
        }
    }
}
