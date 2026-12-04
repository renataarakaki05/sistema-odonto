using System.Globalization;
using System.Text.RegularExpressions;
using SistemaOdonto.Dominio;

namespace SistemaOdonto.Aplicacion.ObrasSociales;

public sealed record FilaPlanilla(string Codigo, string Descripcion, IReadOnlyDictionary<string, decimal> Importes);
public sealed record TablaPlanilla(IReadOnlyList<string> Planes, IReadOnlyList<FilaPlanilla> Filas);

/// <summary>
/// Interpreta una planilla de aranceles como la que manda Galeno:
/// <code>
///   Cod.     | Detalle                        | AZUL / BLANCO | ORO / PLATA
///   06.01    | Consulta de Ortodoncia         | 12345,67      | 12345,67
///   ...
///   Cod.     | Detalle                        | AZUL 200      | PLATA 250      (otra tabla, otros planes)
/// </code>
/// Cada fila "Cod. | Detalle" abre una tabla; sus columnas de planes siguen hasta la primera celda vacía
/// (lo que haya más a la derecha, como las cuentas de copago, se ignora). Una fila es una práctica si su
/// primera celda parece un código ("06.03.01"); el resto (títulos, normas) se saltea.
/// </summary>
public static partial class PlanillaAranceles
{
    [GeneratedRegex(@"^\d{1,3}(\.\d{1,3}){1,3}$")]
    private static partial Regex Codigo();

    public static IReadOnlyList<TablaPlanilla> Interpretar(IReadOnlyList<IReadOnlyList<string?>> filas)
    {
        var tablas = new List<TablaPlanilla>();
        List<(int Columna, string[] Planes)>? columnas = null;
        int colCodigo = 0, colDetalle = 0;
        List<FilaPlanilla>? actuales = null;
        var errores = new List<string>();

        for (var i = 0; i < filas.Count; i++)
        {
            var fila = filas[i];
            var encabezado = BuscarEncabezado(fila);
            if (encabezado is int col)
            {
                colCodigo = col;
                colDetalle = col + 1;
                columnas = [];
                for (var c = col + 2; c < fila.Count && !string.IsNullOrWhiteSpace(fila[c]); c++)
                    columnas.Add((c, fila[c]!.Split('/', StringSplitOptions.TrimEntries | StringSplitOptions.RemoveEmptyEntries)));
                if (columnas.Count == 0) { errores.Add($"Fila {i + 1}: la tabla no tiene columnas de planes."); columnas = null; continue; }
                actuales = [];
                tablas.Add(new TablaPlanilla(columnas.SelectMany(c => c.Planes).ToList(), actuales));
                continue;
            }
            if (columnas is null || actuales is null) continue;

            var codigo = Celda(fila, colCodigo);
            if (codigo is null || !Codigo().IsMatch(codigo)) continue;
            var descripcion = Celda(fila, colDetalle) ?? codigo;

            var importes = new Dictionary<string, decimal>();
            foreach (var (columna, planes) in columnas)
            {
                var texto = Celda(fila, columna);
                if (texto is null) continue;   // sin valor: ese plan no la cubre
                if (!decimal.TryParse(texto, NumberStyles.Float, CultureInfo.InvariantCulture, out var importe) || importe < 0)
                {
                    errores.Add($"Fila {i + 1} ({codigo}): \"{texto}\" no es un importe.");
                    continue;
                }
                foreach (var plan in planes) importes[plan] = Math.Round(importe, 2, MidpointRounding.AwayFromZero);
            }
            actuales.Add(new FilaPlanilla(codigo, descripcion.Length > 200 ? descripcion[..200] : descripcion, importes));
        }

        var repetidos = tablas.SelectMany(t => t.Filas).GroupBy(f => f.Codigo).Where(g => g.Count() > 1).Select(g => g.Key).ToList();
        if (repetidos.Count > 0) errores.Add($"Códigos repetidos: {string.Join(", ", repetidos)}.");
        if (tablas.Sum(t => t.Filas.Count) == 0 && errores.Count == 0)
            errores.Add("No se encontró ninguna tabla con encabezado \"Cod. | Detalle | planes\".");
        if (errores.Count > 0)
            throw new ErrorDeValidacion("archivo", string.Join(" ", errores.Take(5)) + (errores.Count > 5 ? $" (y {errores.Count - 5} más)" : ""));
        return tablas;
    }

    /// <summary>Columna donde empieza un encabezado "Cod. | Detalle", o null.</summary>
    private static int? BuscarEncabezado(IReadOnlyList<string?> fila)
    {
        for (var c = 0; c + 1 < fila.Count; c++)
        {
            var codigo = fila[c]?.Trim().TrimEnd('.', ':').ToUpperInvariant();
            var detalle = fila[c + 1]?.Trim().ToUpperInvariant();
            if (codigo is "COD" or "CODIGO" or "CÓDIGO" && detalle is "DETALLE" or "DESCRIPCION" or "DESCRIPCIÓN" or "PRACTICA" or "PRÁCTICA")
                return c;
        }
        return null;
    }

    private static string? Celda(IReadOnlyList<string?> fila, int columna) =>
        columna < fila.Count && !string.IsNullOrWhiteSpace(fila[columna]) ? fila[columna]!.Trim() : null;
}
