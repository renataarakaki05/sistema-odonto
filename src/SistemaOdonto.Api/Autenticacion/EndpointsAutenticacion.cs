using System.Security.Claims;
using Microsoft.AspNetCore.Authentication;
using SistemaOdonto.Aplicacion.Autenticacion;
using SistemaOdonto.Dominio.Usuarios;

namespace SistemaOdonto.Api.Autenticacion;

public sealed record SolicitudIngreso(string Email, string Contrasena);
public sealed record UsuarioActual(int Id, string Nombre, string Rol);

public static class EndpointsAutenticacion
{
    public const string PoliticaLimite = "ingreso";

    public static void MapearAutenticacion(this IEndpointRouteBuilder app)
    {
        var grupo = app.MapGroup("/api/auth").RequireRateLimiting(PoliticaLimite);

        // Email y contraseña: si son correctos, se abre la sesión.
        grupo.MapPost("/ingresar", async (SolicitudIngreso s, ServicioAutenticacion servicio, HttpContext http, CancellationToken ct) =>
        {
            var resultado = await servicio.IngresarAsync(s.Email ?? "", s.Contrasena ?? "", ct);
            switch (resultado.Estado)
            {
                case EstadoIngreso.Bloqueado:
                    return Results.Problem(
                        $"Demasiados intentos fallidos. La cuenta queda bloqueada {Usuario.DuracionBloqueo.TotalMinutes:0} minutos.",
                        statusCode: StatusCodes.Status423Locked);
                case EstadoIngreso.CredencialesInvalidas:
                    return Results.Problem("Email o contraseña incorrectos.", statusCode: StatusCodes.Status401Unauthorized);
            }

            var usuario = resultado.Usuario!;
            await http.SignInAsync(EsquemasAutenticacion.Sesion, Principal(usuario));
            return Results.Ok(new UsuarioActual(usuario.IdUsuario, usuario.Nombre, usuario.Rol));
        }).AllowAnonymous();

        grupo.MapPost("/salir", async (HttpContext http) =>
        {
            await http.SignOutAsync(EsquemasAutenticacion.Sesion);
            return Results.NoContent();
        }).AllowAnonymous();

        grupo.MapGet("/yo", (ClaimsPrincipal u) => Results.Ok(new UsuarioActual(
            int.Parse(u.FindFirstValue(ClaimTypes.NameIdentifier)!), u.FindFirstValue(ClaimTypes.Name) ?? "", u.FindFirstValue(ClaimTypes.Role) ?? "")));
    }

    private static ClaimsPrincipal Principal(Usuario usuario) => new(new ClaimsIdentity(
    [
        new Claim(ClaimTypes.NameIdentifier, usuario.IdUsuario.ToString()),
        new Claim(ClaimTypes.Name, usuario.Nombre),
        new Claim(ClaimTypes.Role, usuario.Rol),
        new Claim(EsquemasAutenticacion.ClaimSello, usuario.SelloSeguridad.ToString()),
    ], EsquemasAutenticacion.Sesion));
}
