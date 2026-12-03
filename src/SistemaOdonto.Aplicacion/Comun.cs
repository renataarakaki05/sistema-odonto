namespace SistemaOdonto.Aplicacion;

public sealed class NoEncontrado(string mensaje) : Exception(mensaje);

/// <summary>El pedido choca con datos existentes (por ejemplo, un DNI repetido).</summary>
public sealed class Conflicto(string campo, string mensaje) : Exception(mensaje)
{
    public string Campo { get; } = campo;
}

/// <summary>La usuaria con sesión abierta (la provee la API a partir de la cookie).</summary>
public interface IUsuarioActual
{
    /// <summary>Null si el pedido no tiene sesión (por ejemplo, el ingreso).</summary>
    int? IdUsuarioSiHay { get; }

    int IdUsuario => IdUsuarioSiHay ?? throw new InvalidOperationException("No hay una usuaria con sesión abierta.");
}

/// <summary>
/// Hora de Argentina. Las fechas de negocio (turnos, cargos, antecedentes) se guardan en hora
/// local, y el servidor puede estar en otra zona (Azure SQL y App Service trabajan en UTC).
/// </summary>
public static class HoraArgentina
{
    private static readonly TimeZoneInfo Zona = TimeZoneInfo.FindSystemTimeZoneById("America/Argentina/Buenos_Aires");

    public static DateTime Ahora(TimeProvider reloj) => TimeZoneInfo.ConvertTime(reloj.GetUtcNow(), Zona).DateTime;

    public static DateOnly Hoy(TimeProvider reloj) => DateOnly.FromDateTime(Ahora(reloj));
}
