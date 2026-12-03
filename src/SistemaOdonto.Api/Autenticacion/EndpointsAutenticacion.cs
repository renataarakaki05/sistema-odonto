using System.Security.Claims;
using Microsoft.AspNetCore.Authentication;
using SistemaOdonto.Aplicacion.Autenticacion;
using SistemaOdonto.Dominio.Usuarios;

namespace SistemaOdonto.Api.Autenticacion;

public sealed record SolicitudIngreso(string Email, string Contrasena);
public sealed record SolicitudCodigo(string Codigo);
public sealed record RespuestaIngreso(string Paso);
public sealed record UsuarioActual(int Id, string Nombre, string Rol);

public static class EndpointsAutenticacion
{
    public const string PoliticaLimite = "ingreso";

    public static void MapearAutenticacion(this IEndpointRouteBuilder app)
    {
        var grupo = app.MapGroup("/api/auth").RequireRateLimiting(PoliticaLimite);

        // Paso 1: contraseña. Si es correcta, se entrega una cookie corta que solo sirve para el paso 2.
        grupo.MapPost("/ingresar", async (SolicitudIngreso s, ServicioAutenticacion servicio, HttpContext http, CancellationToken ct) =>
        {
            var resultado = await servicio.VerificarContrasenaAsync(s.Email ?? "", s.Contrasena ?? "", ct);
            switch (resultado.Estado)
            {
                case EstadoIngreso.Bloqueado:
                    return Bloqueado();
                case EstadoIngreso.CredencialesInvalidas:
                    return Results.Problem("Email o contraseña incorrectos.", statusCode: StatusCodes.Status401Unauthorized);
            }

            var usuario = resultado.Usuario!;
            var identidad = new ClaimsIdentity([new Claim(ClaimTypes.NameIdentifier, usuario.IdUsuario.ToString())], EsquemasAutenticacion.PasoDos);
            await http.SignInAsync(EsquemasAutenticacion.PasoDos, new ClaimsPrincipal(identidad));
            return Results.Ok(new RespuestaIngreso(resultado.Estado == EstadoIngreso.RequiereConfigurarTotp ? "configurar-app" : "codigo"));
        }).AllowAnonymous();

        // Paso 2 (primera vez): datos para cargar la app de autenticación.
        grupo.MapGet("/app-autenticacion", async (ServicioAutenticacion servicio, ClaimsPrincipal paso, CancellationToken ct) =>
        {
            var configuracion = await servicio.ObtenerConfiguracionTotpAsync(IdUsuario(paso), ct);
            return configuracion is null
                ? Results.Problem("La app de autenticación ya está configurada.", statusCode: StatusCodes.Status409Conflict)
                : Results.Ok(configuracion);
        }).RequireAuthorization(EsquemasAutenticacion.PasoDos);

        // Paso 2: código de la app. Si es correcto, se abre la sesión.
        grupo.MapPost("/codigo", async (SolicitudCodigo s, ServicioAutenticacion servicio, HttpContext http, CancellationToken ct) =>
        {
            var paso = await http.AuthenticateAsync(EsquemasAutenticacion.PasoDos);
            var resultado = await servicio.VerificarCodigoAsync(IdUsuario(paso.Principal!), s.Codigo ?? "", ct);
            switch (resultado.Estado)
            {
                case EstadoCodigo.Bloqueado:
                    await http.SignOutAsync(EsquemasAutenticacion.PasoDos);
                    return Bloqueado();
                case EstadoCodigo.Incorrecto:
                    return Results.Problem("Código incorrecto.", statusCode: StatusCodes.Status401Unauthorized);
            }

            var usuario = resultado.Usuario!;
            await http.SignOutAsync(EsquemasAutenticacion.PasoDos);
            await http.SignInAsync(EsquemasAutenticacion.Sesion, Principal(usuario));
            return Results.Ok(new UsuarioActual(usuario.IdUsuario, usuario.Nombre, usuario.Rol));
        }).RequireAuthorization(EsquemasAutenticacion.PasoDos);

        grupo.MapPost("/salir", async (HttpContext http) =>
        {
            await http.SignOutAsync(EsquemasAutenticacion.Sesion);
            await http.SignOutAsync(EsquemasAutenticacion.PasoDos);
            return Results.NoContent();
        }).AllowAnonymous();

        grupo.MapGet("/yo", (ClaimsPrincipal u) => Results.Ok(new UsuarioActual(
            IdUsuario(u), u.FindFirstValue(ClaimTypes.Name) ?? "", u.FindFirstValue(ClaimTypes.Role) ?? "")));
    }

    private static IResult Bloqueado() => Results.Problem(
        $"Demasiados intentos fallidos. La cuenta queda bloqueada {Usuario.DuracionBloqueo.TotalMinutes:0} minutos.",
        statusCode: StatusCodes.Status423Locked);

    private static int IdUsuario(ClaimsPrincipal principal) => int.Parse(principal.FindFirstValue(ClaimTypes.NameIdentifier)!);

    private static ClaimsPrincipal Principal(Usuario usuario) => new(new ClaimsIdentity(
    [
        new Claim(ClaimTypes.NameIdentifier, usuario.IdUsuario.ToString()),
        new Claim(ClaimTypes.Name, usuario.Nombre),
        new Claim(ClaimTypes.Role, usuario.Rol),
        new Claim(EsquemasAutenticacion.ClaimSello, usuario.SelloSeguridad.ToString()),
    ], EsquemasAutenticacion.Sesion));
}
