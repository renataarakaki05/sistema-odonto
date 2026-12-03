using SistemaOdonto.Api.Pacientes;
using SistemaOdonto.Aplicacion.Agenda;

namespace SistemaOdonto.Api.Agenda;

public sealed record SolicitudCancelacion(string Motivo);
public sealed record SolicitudAsistencia(string Estado);
public sealed record CreadosVarios(IReadOnlyList<int> Ids);

/// <summary>Agenda: ambas usuarias dan, mueven y cancelan turnos, y registran la llegada.</summary>
public static class EndpointsAgenda
{
    public static void MapearAgenda(this IEndpointRouteBuilder app)
    {
        var agenda = app.MapGroup("/api/agenda");

        agenda.MapGet("/odontologas", (ServicioAgenda s, CancellationToken ct) => s.OdontologasAsync(ct));

        // Ejemplo: /api/agenda?desde=2026-12-07&hasta=2026-12-13
        agenda.MapGet("/", (DateOnly desde, DateOnly hasta, ServicioAgenda s, CancellationToken ct) => s.ObtenerAsync(desde, hasta, ct));

        agenda.MapPost("/disponibilidad", async (SolicitudDisponibilidad d, ServicioAgenda s, CancellationToken ct) =>
            Results.Created("/api/agenda", new CreadosVarios(await s.CrearDisponibilidadAsync(d, ct))));

        agenda.MapDelete("/disponibilidad/{id:int}", async (int id, ServicioAgenda s, CancellationToken ct) =>
        {
            await s.EliminarDisponibilidadAsync(id, ct);
            return Results.NoContent();
        });

        var turnos = app.MapGroup("/api/turnos");

        turnos.MapGet("/{id:int}", (int id, ServicioAgenda s, CancellationToken ct) => s.ObtenerTurnoAsync(id, ct));

        turnos.MapPost("/", async (SolicitudTurno t, ServicioAgenda s, CancellationToken ct) =>
        {
            var id = await s.CrearTurnoAsync(t, ct);
            return Results.Created($"/api/turnos/{id}", new Creado(id));
        });

        turnos.MapPut("/{id:int}/horario", async (int id, SolicitudHorario h, ServicioAgenda s, CancellationToken ct) =>
        {
            await s.ReprogramarAsync(id, h, ct);
            return Results.NoContent();
        });

        turnos.MapPost("/{id:int}/cancelar", async (int id, SolicitudCancelacion c, ServicioAgenda s, CancellationToken ct) =>
        {
            await s.CancelarAsync(id, c.Motivo ?? "", ct);
            return Results.NoContent();
        });

        turnos.MapPut("/{id:int}/asistencia", async (int id, SolicitudAsistencia a, ServicioAgenda s, CancellationToken ct) =>
        {
            await s.RegistrarAsistenciaAsync(id, a.Estado ?? "", ct);
            return Results.NoContent();
        });

        turnos.MapPost("/{id:int}/atencion", async (int id, ServicioAgenda s, CancellationToken ct) =>
        {
            await s.ConfirmarAtencionAsync(id, ct);
            return Results.NoContent();
        });
    }
}
