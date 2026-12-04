using Microsoft.AspNetCore.Mvc;
using SistemaOdonto.Api.Pacientes;
using SistemaOdonto.Aplicacion.ObrasSociales;
using SistemaOdonto.Dominio;

namespace SistemaOdonto.Api.ObrasSociales;

public sealed record SolicitudObraSocial(string Nombre, bool Activa = true);
public sealed record SolicitudPlan(string Nombre, int? EdadMinima, int? EdadMaxima, bool Activo = true);
public sealed record SolicitudPrestacion(string Codigo, string Descripcion, bool Activa = true);
public sealed record SolicitudLista(string Nombre, DateOnly VigenteDesde, int? CopiarDe);
public sealed record SolicitudImporte(int IdPrestacion, int IdPlan, decimal? Importe);

/// <summary>Obras sociales, planes, prácticas y listas de aranceles. Las dos usuarias pueden cargarlos.</summary>
public static class EndpointsObrasSociales
{
    private const long TamanoMaximoPlanilla = 5 * 1024 * 1024;

    public static void MapearObrasSociales(this IEndpointRouteBuilder app)
    {
        var grupo = app.MapGroup("/api/obras-sociales");

        grupo.MapGet("/", (ServicioObrasSociales s, CancellationToken ct) => s.ListarAsync(ct));

        grupo.MapPost("/", async (SolicitudObraSocial o, ServicioObrasSociales s, CancellationToken ct) =>
            Results.Created("/api/obras-sociales", new Creado(await s.CrearAsync(o.Nombre ?? "", ct))));

        grupo.MapPut("/{id:int}", async (int id, SolicitudObraSocial o, ServicioObrasSociales s, CancellationToken ct) =>
        {
            await s.ActualizarAsync(id, o.Nombre ?? "", o.Activa, ct);
            return Results.NoContent();
        });

        grupo.MapPost("/{id:int}/planes", async (int id, SolicitudPlan p, ServicioObrasSociales s, CancellationToken ct) =>
            Results.Created("/api/obras-sociales", new Creado(await s.AgregarPlanAsync(id, p.Nombre ?? "", p.EdadMinima, p.EdadMaxima, ct))));

        grupo.MapPut("/{id:int}/planes/{idPlan:int}", async (int id, int idPlan, SolicitudPlan p, ServicioObrasSociales s, CancellationToken ct) =>
        {
            await s.ActualizarPlanAsync(id, idPlan, p.Nombre ?? "", p.EdadMinima, p.EdadMaxima, p.Activo, ct);
            return Results.NoContent();
        });

        grupo.MapGet("/{id:int}/prestaciones", (int id, ServicioObrasSociales s, CancellationToken ct) => s.PrestacionesAsync(id, ct));

        grupo.MapPost("/{id:int}/prestaciones", async (int id, SolicitudPrestacion p, ServicioObrasSociales s, CancellationToken ct) =>
            Results.Created($"/api/obras-sociales/{id}/prestaciones", new Creado(await s.CrearPrestacionAsync(id, p.Codigo ?? "", p.Descripcion ?? "", ct))));

        grupo.MapPut("/{id:int}/prestaciones/{idPrestacion:int}", async (int id, int idPrestacion, SolicitudPrestacion p, ServicioObrasSociales s, CancellationToken ct) =>
        {
            await s.ActualizarPrestacionAsync(id, idPrestacion, p.Codigo ?? "", p.Descripcion ?? "", p.Activa, ct);
            return Results.NoContent();
        });

        grupo.MapGet("/{id:int}/listas", (int id, ServicioObrasSociales s, CancellationToken ct) => s.ListasAsync(id, ct));

        grupo.MapGet("/{id:int}/listas/{idLista:int}", (int id, int idLista, ServicioObrasSociales s, CancellationToken ct) =>
            s.ObtenerListaAsync(id, idLista, ct));

        grupo.MapPost("/{id:int}/listas", async (int id, SolicitudLista l, ServicioObrasSociales s, CancellationToken ct) =>
        {
            var idLista = await s.CrearListaAsync(id, l.Nombre ?? "", l.VigenteDesde, l.CopiarDe, ct);
            return Results.Created($"/api/obras-sociales/{id}/listas/{idLista}", new Creado(idLista));
        });

        grupo.MapPut("/{id:int}/listas/{idLista:int}/importe", async (int id, int idLista, SolicitudImporte i, ServicioObrasSociales s, CancellationToken ct) =>
        {
            await s.FijarImporteAsync(id, idLista, i.IdPrestacion, i.IdPlan, i.Importe, ct);
            return Results.NoContent();
        });

        grupo.MapDelete("/{id:int}/listas/{idLista:int}", async (int id, int idLista, ServicioObrasSociales s, CancellationToken ct) =>
        {
            await s.BorrarListaAsync(id, idLista, ct);
            return Results.NoContent();
        });

        // La planilla que manda la obra social (por ejemplo, la de Galeno). La cookie SameSite=Strict
        // ya impide que otra página la mande en nombre de la usuaria, así que no hace falta antiforgery.
        grupo.MapPost("/{id:int}/listas/importar", async (int id, [FromForm] string? nombre, [FromForm] DateOnly? vigenteDesde,
            IFormFile? archivo, ServicioObrasSociales s, CancellationToken ct) =>
        {
            new Validador()
                .Si(archivo is null || archivo.Length == 0, "archivo", "Elegí el archivo de la planilla.")
                .Si(archivo is { Length: > TamanoMaximoPlanilla }, "archivo", "El archivo es demasiado grande (máximo 5 MB).")
                .Si(vigenteDesde is null, "vigenteDesde", "Falta la fecha desde la que rige.")
                .Lanzar();
            using var flujo = new MemoryStream();
            await archivo!.CopyToAsync(flujo, ct);
            flujo.Position = 0;
            return Results.Ok(await s.ImportarAsync(id, nombre ?? "", vigenteDesde!.Value, flujo, ct));
        }).DisableAntiforgery();
    }
}
