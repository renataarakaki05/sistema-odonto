namespace SistemaOdonto.Dominio.ObrasSociales;

/// <summary>
/// Obra social con la que trabaja el consultorio. No se borra (tiene pacientes y aranceles): se desactiva.
/// </summary>
public class ObraSocial
{
    public int IdObraSocial { get; private set; }
    public string Nombre { get; private set; } = "";
    public bool Activa { get; private set; } = true;

    private readonly List<PlanObraSocial> _planes = [];
    public IReadOnlyCollection<PlanObraSocial> Planes => _planes;

    private ObraSocial() { } // EF Core

    public static ObraSocial Crear(string nombre)
    {
        var obra = new ObraSocial();
        obra.Actualizar(nombre, activa: true);
        return obra;
    }

    public void Actualizar(string nombre, bool activa)
    {
        Nombre = Texto.Obligatorio(nombre, 100, "nombre", "el nombre");
        Activa = activa;
    }

    public PlanObraSocial AgregarPlan(string nombre, int? edadMinima, int? edadMaxima)
    {
        var plan = PlanObraSocial.Crear(IdObraSocial, nombre, edadMinima, edadMaxima);
        if (_planes.Any(p => Texto.MismoNombre(p.Nombre, plan.Nombre)))
            throw new ErrorDeValidacion("nombre", "Esa obra social ya tiene un plan con ese nombre.");
        _planes.Add(plan);
        return plan;
    }
}

/// <summary>Plan de una obra social. La edad de cobertura es la de ortodoncia (Medifé: de 8 a 18 años).</summary>
public class PlanObraSocial
{
    public int IdPlan { get; private set; }
    public int IdObraSocial { get; private set; }
    public string Nombre { get; private set; } = "";
    public byte? EdadMinima { get; private set; }
    public byte? EdadMaxima { get; private set; }
    public bool Activo { get; private set; } = true;

    private PlanObraSocial() { } // EF Core

    internal static PlanObraSocial Crear(int idObraSocial, string nombre, int? edadMinima, int? edadMaxima)
    {
        var plan = new PlanObraSocial { IdObraSocial = idObraSocial };
        plan.Actualizar(nombre, edadMinima, edadMaxima, activo: true);
        return plan;
    }

    public void Actualizar(string nombre, int? edadMinima, int? edadMaxima, bool activo)
    {
        new Validador()
            .Si(edadMinima is < 0 or > 120, "edadMinima", "Revisá la edad mínima.")
            .Si(edadMaxima is < 0 or > 120, "edadMaxima", "Revisá la edad máxima.")
            .Si(edadMinima > edadMaxima, "edadMaxima", "La edad máxima no puede ser menor que la mínima.")
            .Lanzar();
        Nombre = Texto.Obligatorio(nombre, 100, "nombre", "el nombre del plan");
        EdadMinima = (byte?)edadMinima;
        EdadMaxima = (byte?)edadMaxima;
        Activo = activo;
    }

    /// <summary>Si el plan cubre a un paciente de esa edad (sin límites, cubre siempre).</summary>
    public bool CubreEdad(int edad) => (EdadMinima is null || edad >= EdadMinima) && (EdadMaxima is null || edad <= EdadMaxima);
}

/// <summary>Práctica del catálogo de una obra social ("06.03.01 Cuota 1 - Ortodoncia Fija").</summary>
public class Prestacion
{
    public int IdPrestacion { get; private set; }
    public int IdObraSocial { get; private set; }
    public string Codigo { get; private set; } = "";
    public string Descripcion { get; private set; } = "";
    public bool Activa { get; private set; } = true;

    private Prestacion() { } // EF Core

    public static Prestacion Crear(int idObraSocial, string codigo, string descripcion)
    {
        var prestacion = new Prestacion { IdObraSocial = idObraSocial };
        prestacion.Actualizar(codigo, descripcion, activa: true);
        return prestacion;
    }

    public void Actualizar(string codigo, string descripcion, bool activa)
    {
        var limpio = Texto.Obligatorio(codigo, 20, "codigo", "el código");
        new Validador().Si(!limpio.All(c => char.IsAsciiLetterOrDigit(c) || c is '.' or '-' or '/'), "codigo",
            "El código solo puede tener números, letras, puntos y guiones.").Lanzar();
        Codigo = limpio;
        Descripcion = Texto.Obligatorio(descripcion, 200, "descripcion", "el detalle");
        Activa = activa;
    }
}

/// <summary>
/// Lista de valores de una obra social, vigente desde una fecha hasta que empieza la siguiente.
/// Las anteriores se guardan: cada mes se liquida con los valores que regían.
/// </summary>
public class ListaArancel
{
    public int IdLista { get; private set; }
    public int IdObraSocial { get; private set; }
    public string Nombre { get; private set; } = "";
    public DateOnly VigenteDesde { get; private set; }
    public int IdUsuario { get; private set; }
    public DateTime FechaCarga { get; private set; }

    private readonly List<Arancel> _aranceles = [];
    public IReadOnlyCollection<Arancel> Aranceles => _aranceles;

    private ListaArancel() { } // EF Core

    public static ListaArancel Crear(int idObraSocial, string nombre, DateOnly vigenteDesde, int idUsuario, DateTime ahora) => new()
    {
        IdObraSocial = idObraSocial,
        Nombre = Texto.Obligatorio(nombre, 100, "nombre", "el nombre de la lista"),
        VigenteDesde = vigenteDesde,
        IdUsuario = idUsuario,
        FechaCarga = ahora,
    };

    /// <summary>Fija lo que paga una práctica en un plan; null lo saca de la lista (el plan no la cubre).</summary>
    public void FijarImporte(int idPrestacion, int idPlan, decimal? importe)
    {
        var actual = _aranceles.SingleOrDefault(a => a.IdPrestacion == idPrestacion && a.IdPlan == idPlan);
        if (importe is null)
        {
            if (actual is not null) _aranceles.Remove(actual);
            return;
        }
        new Validador()
            .Si(importe < 0, "importe", "El importe no puede ser negativo.")
            .Si(importe > 99_999_999, "importe", "Revisá el importe.")
            .Lanzar();
        var redondeado = Math.Round(importe.Value, 2, MidpointRounding.AwayFromZero);
        if (actual is null) _aranceles.Add(new Arancel(IdLista, idPrestacion, idPlan, IdObraSocial, redondeado));
        else actual.Importe = redondeado;
    }
}

/// <summary>Lo que paga una práctica, en un plan, según una lista.</summary>
public class Arancel
{
    public int IdLista { get; private set; }
    public int IdPrestacion { get; private set; }
    public int IdPlan { get; private set; }
    public int IdObraSocial { get; private set; }
    public decimal Importe { get; internal set; }

    private Arancel() { } // EF Core

    internal Arancel(int idLista, int idPrestacion, int idPlan, int idObraSocial, decimal importe)
    {
        IdLista = idLista;
        IdPrestacion = idPrestacion;
        IdPlan = idPlan;
        IdObraSocial = idObraSocial;
        Importe = importe;
    }
}

internal static class Texto
{
    public static string Obligatorio(string? texto, int largo, string campo, string nombre)
    {
        var limpio = texto?.Trim() ?? "";
        new Validador()
            .Si(limpio.Length == 0, campo, $"Falta {nombre}.")
            .Si(limpio.Length > largo, campo, $"{char.ToUpper(nombre[0])}{nombre[1..]} es demasiado largo.")
            .Lanzar();
        return limpio;
    }

    /// <summary>"medife" y "Medifé" son el mismo nombre (como hace la base con Modern_Spanish_CI_AI).</summary>
    public static bool MismoNombre(string a, string b) =>
        string.Compare(a.Trim(), b.Trim(), System.Globalization.CultureInfo.GetCultureInfo("es-AR"),
            System.Globalization.CompareOptions.IgnoreCase | System.Globalization.CompareOptions.IgnoreNonSpace) == 0;
}
