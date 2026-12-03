using System.Security.Claims;
using System.Threading.RateLimiting;
using Microsoft.AspNetCore.Authentication;
using Microsoft.AspNetCore.Authentication.Cookies;
using Microsoft.AspNetCore.Authorization;
using SistemaOdonto.Aplicacion.Autenticacion;

namespace SistemaOdonto.Api.Autenticacion;

/// <summary>
/// Sesión con cookies HttpOnly (el JavaScript de la página no puede leerlas) y SameSite=Strict
/// (el navegador no las manda desde otros sitios, lo que evita ataques CSRF). Frontend y API se
/// sirven desde el mismo dominio, así que no hace falta CORS ni guardar tokens en el navegador.
/// </summary>
public static class EsquemasAutenticacion
{
    public const string Sesion = "Sesion";
    public const string PasoDos = "PasoDos";
    public const string ClaimSello = "sello";

    public static readonly TimeSpan DuracionSesion = TimeSpan.FromHours(8);
    public static readonly TimeSpan DuracionPasoDos = TimeSpan.FromMinutes(5);

    public static IServiceCollection AgregarAutenticacion(this IServiceCollection servicios, IHostEnvironment entorno)
    {
        servicios.AddAuthentication(Sesion)
            .AddCookie(Sesion, o =>
            {
                Configurar(o, "odonto.sesion", entorno);
                o.ExpireTimeSpan = DuracionSesion;
                o.SlidingExpiration = true;
                o.Events.OnValidatePrincipal = ValidarSello;
            })
            .AddCookie(PasoDos, o =>
            {
                Configurar(o, "odonto.paso2", entorno);
                o.ExpireTimeSpan = DuracionPasoDos;
                o.SlidingExpiration = false;
            });

        servicios.AddAuthorizationBuilder()
            // Todo endpoint exige sesión salvo que diga lo contrario.
            .SetFallbackPolicy(new AuthorizationPolicyBuilder(Sesion).RequireAuthenticatedUser().Build())
            .AddPolicy(PasoDos, p => p.AddAuthenticationSchemes(PasoDos).RequireAuthenticatedUser());

        // Frena la prueba masiva de contraseñas desde una misma IP (además del bloqueo por cuenta).
        servicios.AddRateLimiter(o =>
        {
            o.RejectionStatusCode = StatusCodes.Status429TooManyRequests;
            o.AddPolicy(EndpointsAutenticacion.PoliticaLimite, http => RateLimitPartition.GetFixedWindowLimiter(
                http.Connection.RemoteIpAddress?.ToString() ?? "desconocida",
                _ => new FixedWindowRateLimiterOptions
                {
                    PermitLimit = http.RequestServices.GetRequiredService<IConfiguration>()
                        .GetValue("Autenticacion:SolicitudesPorMinuto", 20),
                    Window = TimeSpan.FromMinutes(1),
                }));
        });

        return servicios;
    }

    private static void Configurar(CookieAuthenticationOptions o, string nombre, IHostEnvironment entorno)
    {
        o.Cookie.Name = nombre;
        o.Cookie.HttpOnly = true;
        o.Cookie.SameSite = SameSiteMode.Strict;
        // En desarrollo el frontend corre en http://localhost; en producción, siempre HTTPS.
        o.Cookie.SecurePolicy = entorno.IsDevelopment() ? CookieSecurePolicy.SameAsRequest : CookieSecurePolicy.Always;
        // Es una API: sin sesión responde 401/403 en vez de redirigir a una página de login.
        o.Events.OnRedirectToLogin = c => { c.Response.StatusCode = StatusCodes.Status401Unauthorized; return Task.CompletedTask; };
        o.Events.OnRedirectToAccessDenied = c => { c.Response.StatusCode = StatusCodes.Status403Forbidden; return Task.CompletedTask; };
    }

    /// <summary>Corta la sesión si la usuaria fue desactivada o cambió su contraseña o su app.</summary>
    private static async Task ValidarSello(CookieValidatePrincipalContext contexto)
    {
        var principal = contexto.Principal!;
        var vigente = int.TryParse(principal.FindFirstValue(ClaimTypes.NameIdentifier), out var id)
            && Guid.TryParse(principal.FindFirstValue(ClaimSello), out var sello)
            && await contexto.HttpContext.RequestServices.GetRequiredService<ServicioAutenticacion>()
                .SesionVigenteAsync(id, sello, contexto.HttpContext.RequestAborted);
        if (!vigente)
        {
            contexto.RejectPrincipal();
            await contexto.HttpContext.SignOutAsync(Sesion);
        }
    }
}
