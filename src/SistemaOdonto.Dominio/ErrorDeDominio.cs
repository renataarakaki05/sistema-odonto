namespace SistemaOdonto.Dominio;

/// <summary>Datos que no cumplen una regla del negocio. Lleva un mensaje por campo para mostrar en el formulario.</summary>
public sealed class ErrorDeValidacion(IReadOnlyDictionary<string, string> errores)
    : Exception(string.Join(" ", errores.Values))
{
    public IReadOnlyDictionary<string, string> Errores { get; } = errores;

    public ErrorDeValidacion(string campo, string mensaje) : this(new Dictionary<string, string> { [campo] = mensaje }) { }
}

/// <summary>Junta los errores de varios campos y los lanza todos juntos.</summary>
public sealed class Validador
{
    private readonly Dictionary<string, string> _errores = [];

    public Validador Si(bool condicion, string campo, string mensaje)
    {
        if (condicion && !_errores.ContainsKey(campo)) _errores[campo] = mensaje;
        return this;
    }

    public void Lanzar()
    {
        if (_errores.Count > 0) throw new ErrorDeValidacion(_errores);
    }
}
