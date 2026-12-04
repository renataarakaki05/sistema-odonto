using System.Globalization;
using System.IO.Compression;
using System.Xml.Linq;
using SistemaOdonto.Aplicacion.ObrasSociales;
using SistemaOdonto.Dominio;

namespace SistemaOdonto.Infraestructura.ObrasSociales;

/// <summary>
/// Lee la primera hoja de un .xlsx sin librerías externas: un .xlsx es un zip con XML adentro.
/// Los números salen como texto con punto decimal ("12345.67"), las fechas como el número de serie de Excel.
/// </summary>
public sealed class LectorPlanillaXlsx : ILectorPlanilla
{
    private static readonly XNamespace Hoja = "http://schemas.openxmlformats.org/spreadsheetml/2006/main";
    private static readonly XNamespace Relaciones = "http://schemas.openxmlformats.org/officeDocument/2006/relationships";
    private static readonly XNamespace RelacionesPaquete = "http://schemas.openxmlformats.org/package/2006/relationships";
    private const int MaximoFilas = 5000, MaximoColumnas = 50;
    private const long MaximoDescomprimido = 100L * 1024 * 1024;

    public IReadOnlyList<IReadOnlyList<string?>> Leer(Stream archivo)
    {
        try
        {
            // El zip necesita ir y venir por el archivo: se copia a memoria (el tamaño ya lo limita la API).
            using var copia = new MemoryStream();
            archivo.CopyTo(copia);
            copia.Position = 0;
            using var zip = new ZipArchive(copia, ZipArchiveMode.Read);
            var textos = TextosCompartidos(zip);
            var hoja = Cargar(zip, RutaPrimeraHoja(zip)) ?? throw NoEsPlanilla();

            var filas = new List<IReadOnlyList<string?>>();
            foreach (var fila in hoja.Descendants(Hoja + "row"))
            {
                var numero = (int?)fila.Attribute("r") ?? filas.Count + 1;
                if (numero > MaximoFilas) break;
                while (filas.Count < numero - 1) filas.Add([]);   // filas vacías que el archivo no escribe

                var celdas = new List<string?>();
                foreach (var celda in fila.Elements(Hoja + "c"))
                {
                    var columna = Columna((string?)celda.Attribute("r")) ?? celdas.Count;
                    if (columna >= MaximoColumnas) continue;
                    while (celdas.Count < columna) celdas.Add(null);
                    celdas.Add(Valor(celda, textos));
                }
                filas.Add(celdas);
            }
            return filas;
        }
        catch (Exception e) when (e is InvalidDataException or System.Xml.XmlException)
        {
            throw NoEsPlanilla();
        }
    }

    private static ErrorDeValidacion NoEsPlanilla() =>
        new("archivo", "El archivo no es una planilla de Excel (.xlsx). Si es .xls, abrilo y guardalo como .xlsx.");

    private static string? Valor(XElement celda, IReadOnlyList<string> textos)
    {
        var tipo = (string?)celda.Attribute("t");
        if (tipo == "inlineStr") return string.Concat(celda.Descendants(Hoja + "t").Select(t => t.Value));
        var valor = celda.Element(Hoja + "v")?.Value;
        if (valor is null) return null;
        return tipo switch
        {
            "s" => int.TryParse(valor, out var i) && i < textos.Count ? textos[i] : null,
            "b" => valor == "1" ? "VERDADERO" : "FALSO",
            "e" => null,
            // Números: se normalizan a punto decimal y sin notación científica.
            _ => double.TryParse(valor, NumberStyles.Float, CultureInfo.InvariantCulture, out var n) && Math.Abs(n) < 1e15
                ? ((decimal)n).ToString(CultureInfo.InvariantCulture) : valor,
        };
    }

    private static List<string> TextosCompartidos(ZipArchive zip) =>
        Cargar(zip, "xl/sharedStrings.xml")?.Root?.Elements(Hoja + "si")
            .Select(si => string.Concat(si.Descendants(Hoja + "t").Select(t => t.Value)))
            .ToList() ?? [];

    private static string RutaPrimeraHoja(ZipArchive zip)
    {
        var libro = Cargar(zip, "xl/workbook.xml");
        var idRelacion = (string?)libro?.Descendants(Hoja + "sheet").FirstOrDefault()?.Attribute(Relaciones + "id");
        var destino = (string?)Cargar(zip, "xl/_rels/workbook.xml.rels")?.Descendants(RelacionesPaquete + "Relationship")
            .FirstOrDefault(r => (string?)r.Attribute("Id") == idRelacion)?.Attribute("Target");
        if (destino is null) return "xl/worksheets/sheet1.xml";
        return destino.StartsWith('/') ? destino.TrimStart('/') : "xl/" + destino;
    }

    private static XDocument? Cargar(ZipArchive zip, string ruta)
    {
        var entrada = zip.GetEntry(ruta);
        if (entrada is null) return null;
        if (entrada.Length > MaximoDescomprimido) throw NoEsPlanilla();   // un zip armado para ocupar gigas al abrirse
        using var flujo = entrada.Open();
        return XDocument.Load(flujo);
    }

    /// <summary>"C12" → 2 (columna C, contando desde 0).</summary>
    private static int? Columna(string? referencia)
    {
        if (string.IsNullOrEmpty(referencia)) return null;
        var columna = 0;
        foreach (var c in referencia.TakeWhile(char.IsAsciiLetterUpper)) columna = columna * 26 + (c - 'A' + 1);
        return columna == 0 ? null : columna - 1;
    }
}
