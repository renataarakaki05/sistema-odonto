using SistemaOdonto.Api.Pacientes;
using SistemaOdonto.Aplicacion.Cobros;

namespace SistemaOdonto.Api.Cobros;

public sealed record SolicitudAnulacion(string Motivo);
public sealed record SolicitudAplicaciones(IReadOnlyList<SolicitudAplicacion> Aplicaciones);

/// <summary>Cobros y deudas. Ambas usuarias pueden cobrar (decisión del cliente); todo queda en la auditoría.</summary>
public static class EndpointsCobros
{
    public static void MapearCobros(this IEndpointRouteBuilder app)
    {
        var cobros = app.MapGroup("/api/cobros");
        cobros.MapGet("/deudores", (ServicioCobros s, CancellationToken ct) => s.DeudoresAsync(ct));
        cobros.MapGet("/transferencias-sin-factura", (ServicioCobros s, CancellationToken ct) => s.TransferenciasSinFacturaAsync(ct));

        var cuenta = app.MapGroup("/api/pacientes/{id:int}");

        cuenta.MapGet("/cuenta", (int id, ServicioCobros s, CancellationToken ct) => s.CuentaAsync(id, ct));

        cuenta.MapPost("/cargos", async (int id, SolicitudCargo c, ServicioCobros s, CancellationToken ct) =>
            Results.Created($"/api/pacientes/{id}/cuenta", new Creado(await s.CrearCargoAsync(id, c, ct))));

        cuenta.MapPost("/cargos/{idCargo:int}/anular", async (int id, int idCargo, SolicitudAnulacion a, ServicioCobros s, CancellationToken ct) =>
        {
            await s.AnularCargoAsync(id, idCargo, a.Motivo ?? "", ct);
            return Results.NoContent();
        });

        cuenta.MapPost("/pagos", async (int id, SolicitudPago p, ServicioCobros s, CancellationToken ct) =>
            Results.Created($"/api/pacientes/{id}/cuenta", new Creado(await s.RegistrarPagoAsync(id, p, ct))));

        cuenta.MapPost("/pagos/{idPago:int}/aplicaciones", async (int id, int idPago, SolicitudAplicaciones a, ServicioCobros s, CancellationToken ct) =>
        {
            await s.AplicarPagoAsync(id, idPago, a.Aplicaciones ?? [], ct);
            return Results.NoContent();
        });

        cuenta.MapDelete("/pagos/{idPago:int}/aplicaciones/{idPagoCargo:int}", async (int id, int idPago, int idPagoCargo, ServicioCobros s, CancellationToken ct) =>
        {
            await s.DesaplicarAsync(id, idPago, idPagoCargo, ct);
            return Results.NoContent();
        });

        cuenta.MapPost("/pagos/{idPago:int}/anular", async (int id, int idPago, SolicitudAnulacion a, ServicioCobros s, CancellationToken ct) =>
        {
            await s.AnularPagoAsync(id, idPago, a.Motivo ?? "", ct);
            return Results.NoContent();
        });

        cuenta.MapPut("/pagos/{idPago:int}/factura", async (int id, int idPago, SolicitudFactura f, ServicioCobros s, CancellationToken ct) =>
        {
            await s.RegistrarFacturaAsync(id, idPago, f, ct);
            return Results.NoContent();
        });

        cuenta.MapPost("/contactos", async (int id, SolicitudContacto c, ServicioCobros s, CancellationToken ct) =>
        {
            await s.RegistrarContactoAsync(id, c, ct);
            return Results.NoContent();
        });
    }
}
