using SistemaOdonto.Api.Cobros;
using SistemaOdonto.Api.Pacientes;
using SistemaOdonto.Aplicacion.Consultas;

namespace SistemaOdonto.Api.Consultas;

public sealed record SolicitudAclaracion(string Texto);

/// <summary>Historia clínica. Ambas usuarias pueden escribir (el cliente pidió que las dos hagan todo).</summary>
public static class EndpointsConsultas
{
    public static void MapearConsultas(this IEndpointRouteBuilder app)
    {
        app.MapGet("/api/consultas/sin-cobrar", (ServicioConsultas s, CancellationToken ct) => s.SinCobrarAsync(ct));

        var grupo = app.MapGroup("/api/pacientes/{id:int}/consultas");

        grupo.MapGet("/", (int id, ServicioConsultas s, CancellationToken ct) => s.HistoriaAsync(id, ct));

        grupo.MapPost("/", async (int id, SolicitudConsulta c, ServicioConsultas s, CancellationToken ct) =>
            Results.Created($"/api/pacientes/{id}/consultas", new Creado(await s.CrearAsync(id, c, ct))));

        grupo.MapPut("/{idConsulta:int}", async (int id, int idConsulta, SolicitudConsulta c, ServicioConsultas s, CancellationToken ct) =>
        {
            await s.CorregirAsync(id, idConsulta, c, ct);
            return Results.NoContent();
        });

        grupo.MapPost("/{idConsulta:int}/aclaraciones", async (int id, int idConsulta, SolicitudAclaracion a, ServicioConsultas s, CancellationToken ct) =>
        {
            await s.AclararAsync(id, idConsulta, a.Texto ?? "", ct);
            return Results.NoContent();
        });

        grupo.MapPost("/{idConsulta:int}/cargo", async (int id, int idConsulta, SolicitudCargoConsulta c, ServicioConsultas s, CancellationToken ct) =>
            Results.Created($"/api/pacientes/{id}/cuenta", new Creado(await s.GenerarCargoAsync(id, idConsulta, c, ct))));

        grupo.MapPut("/{idConsulta:int}/sin-cargo", async (int id, int idConsulta, SolicitudAnulacion m, ServicioConsultas s, CancellationToken ct) =>
        {
            await s.MarcarSinCargoAsync(id, idConsulta, m.Motivo ?? "", ct);
            return Results.NoContent();
        });

        grupo.MapDelete("/{idConsulta:int}/sin-cargo", async (int id, int idConsulta, ServicioConsultas s, CancellationToken ct) =>
        {
            await s.DesmarcarSinCargoAsync(id, idConsulta, ct);
            return Results.NoContent();
        });
    }
}
