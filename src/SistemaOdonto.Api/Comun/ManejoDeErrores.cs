using System.Security.Claims;
using Microsoft.AspNetCore.Diagnostics;
using SistemaOdonto.Aplicacion;
using SistemaOdonto.Dominio;

namespace SistemaOdonto.Api.Comun;

/// <summary>
/// Traduce los errores de negocio a respuestas HTTP con ProblemDetails, que el frontend muestra
/// junto a cada campo. Cualquier otro error queda como 500 sin detalles internos.
/// </summary>
public sealed class ManejadorErrores(IProblemDetailsService problemas) : IExceptionHandler
{
    public async ValueTask<bool> TryHandleAsync(HttpContext http, Exception error, CancellationToken ct)
    {
        var (estado, titulo, errores) = error switch
        {
            ErrorDeValidacion v => (StatusCodes.Status400BadRequest, "Hay datos para corregir.", v.Errores),
            Conflicto c => (StatusCodes.Status409Conflict, c.Message, new Dictionary<string, string> { [c.Campo] = c.Message }),
            NoEncontrado n => (StatusCodes.Status404NotFound, n.Message, null),
            _ => (0, "", null),
        };
        if (estado == 0) return false;

        http.Response.StatusCode = estado;
        var detalle = new Microsoft.AspNetCore.Mvc.ProblemDetails { Status = estado, Title = titulo, Detail = titulo };
        if (errores is not null)
            detalle.Extensions["errors"] = errores.ToDictionary(e => e.Key, e => new[] { e.Value });
        return await problemas.TryWriteAsync(new ProblemDetailsContext { HttpContext = http, ProblemDetails = detalle, Exception = error });
    }
}

/// <summary>La usuaria de la cookie de sesión.</summary>
public sealed class UsuarioActualHttp(IHttpContextAccessor accesor) : IUsuarioActual
{
    public int IdUsuario =>
        int.TryParse(accesor.HttpContext?.User.FindFirstValue(ClaimTypes.NameIdentifier), out var id)
            ? id
            : throw new InvalidOperationException("No hay una usuaria con sesión abierta.");
}
