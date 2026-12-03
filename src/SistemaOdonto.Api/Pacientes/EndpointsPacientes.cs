using SistemaOdonto.Aplicacion.Pacientes;
using SistemaOdonto.Dominio.Pacientes;

namespace SistemaOdonto.Api.Pacientes;

public sealed record SolicitudAntecedente(string Tipo, string Descripcion, bool EsAlerta);
public sealed record Creado(int Id);

/// <summary>Ambas usuarias (odontóloga y recepcionista) pueden ver y editar pacientes, según pidió el cliente.</summary>
public static class EndpointsPacientes
{
    public static void MapearPacientes(this IEndpointRouteBuilder app)
    {
        app.MapGet("/api/catalogos", () => Results.Ok(new
        {
            obrasSociales = ObrasSociales.Todas,
            tiposAntecedente = TiposAntecedente.Todos,
            metodosPago = Dominio.Cobros.MetodosPago.Todos,
            mediosContacto = Dominio.Cobros.MediosContacto.Todos,
        }));

        var grupo = app.MapGroup("/api/pacientes");

        grupo.MapGet("/", (string? buscar, ServicioPacientes s, CancellationToken ct) => s.BuscarAsync(buscar, ct));

        grupo.MapGet("/{id:int}", (int id, ServicioPacientes s, CancellationToken ct) => s.ObtenerAsync(id, ct));

        grupo.MapPost("/", async (DatosPaciente datos, ServicioPacientes s, CancellationToken ct) =>
        {
            var id = await s.CrearAsync(datos, ct);
            return Results.Created($"/api/pacientes/{id}", new Creado(id));
        });

        grupo.MapPut("/{id:int}", async (int id, DatosPaciente datos, ServicioPacientes s, CancellationToken ct) =>
        {
            await s.ActualizarAsync(id, datos, ct);
            return Results.NoContent();
        });

        grupo.MapPost("/{id:int}/antecedentes", async (int id, SolicitudAntecedente a, ServicioPacientes s, CancellationToken ct) =>
        {
            var idAntecedente = await s.AgregarAntecedenteAsync(id, a.Tipo ?? "", a.Descripcion ?? "", a.EsAlerta, ct);
            return Results.Created($"/api/pacientes/{id}", new Creado(idAntecedente));
        });

        // Baja lógica: el antecedente queda guardado con fecha y usuaria de baja.
        grupo.MapDelete("/{id:int}/antecedentes/{idAntecedente:int}", async (int id, int idAntecedente, ServicioPacientes s, CancellationToken ct) =>
        {
            await s.DarDeBajaAntecedenteAsync(id, idAntecedente, ct);
            return Results.NoContent();
        });
    }
}
