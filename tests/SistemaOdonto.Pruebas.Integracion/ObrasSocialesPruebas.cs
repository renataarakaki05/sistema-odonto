using System.IO.Compression;
using System.Net;
using System.Net.Http.Json;
using System.Security;
using System.Text;

namespace SistemaOdonto.Pruebas.Integracion;

[Collection(ColeccionApi.Nombre)]
public class ObrasSocialesPruebas(ApiConBase api)
{
    private record Creado(int Id);
    private record Plan(int Id, string Nombre, int? EdadMinima, int? EdadMaxima, bool Activo);
    private record Obra(int Id, string Nombre, bool Activa, List<Plan> Planes);
    private record Practica(int Id, string Codigo, string Descripcion, bool Activa);
    private record Lista(int Id, string Nombre, DateOnly VigenteDesde, string CargadaPor, int CantidadValores);
    private record Fila(int IdPrestacion, string Codigo, string Descripcion, Dictionary<int, decimal> Importes);
    private record DetalleLista(int Id, string Nombre, DateOnly VigenteDesde, List<Fila> Filas);
    private record Importacion(int IdLista, int Prestaciones, int PrestacionesNuevas, int Valores, List<string> Planes);

    private static string Nombre(string prefijo) => $"{prefijo} {Guid.NewGuid():N}"[..30];

    private static async Task<int> IdAsync(HttpResponseMessage r)
    {
        Assert.Equal(HttpStatusCode.Created, r.StatusCode);
        return (await r.Content.ReadFromJsonAsync<Creado>())!.Id;
    }

    /// <summary>Un .xlsx mínimo (solo la hoja, con textos en línea), como lo guardaría Excel.</summary>
    private static byte[] Planilla(params string?[][] filas)
    {
        var hoja = new StringBuilder("""<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><sheetData>""");
        for (var f = 0; f < filas.Length; f++)
        {
            hoja.Append($"""<row r="{f + 1}">""");
            for (var c = 0; c < filas[f].Length; c++)
            {
                var valor = filas[f][c];
                if (valor is null) continue;
                var celda = $"{(char)('A' + c)}{f + 1}";
                // Los códigos ("06.01") son texto, como en la planilla real; los importes, números.
                hoja.Append(c >= 2 && decimal.TryParse(valor, System.Globalization.CultureInfo.InvariantCulture, out _)
                    ? $"""<c r="{celda}"><v>{valor}</v></c>"""
                    : $"""<c r="{celda}" t="inlineStr"><is><t>{SecurityElement.Escape(valor)}</t></is></c>""");
            }
            hoja.Append("</row>");
        }
        hoja.Append("</sheetData></worksheet>");

        using var memoria = new MemoryStream();
        using (var zip = new ZipArchive(memoria, ZipArchiveMode.Create))
        {
            using var escritor = new StreamWriter(zip.CreateEntry("xl/worksheets/sheet1.xml").Open());
            escritor.Write(hoja.ToString());
        }
        return memoria.ToArray();
    }

    private static MultipartFormDataContent Formulario(byte[] archivo, string nombre, string vigenteDesde) => new()
    {
        { new ByteArrayContent(archivo), "archivo", "aranceles.xlsx" },
        { new StringContent(nombre), "nombre" },
        { new StringContent(vigenteDesde), "vigenteDesde" },
    };

    [FactConBase]
    public async Task Vienen_cargadas_las_obras_sociales_del_consultorio()
    {
        var (cliente, _) = await api.ClienteConSesionAsync();
        var obras = (await cliente.GetFromJsonAsync<List<Obra>>("/api/obras-sociales"))!;

        Assert.Contains(obras, o => o.Nombre == "OSDE");
        var medife = obras.Single(o => o.Nombre == "Medifé");
        Assert.Contains(medife.Planes, p => p is { Nombre: "Platinum", EdadMinima: 8, EdadMaxima: 25 });
    }

    [FactConBase]
    public async Task Alta_de_obra_social_plan_y_practica_sin_repetidos()
    {
        var (cliente, _) = await api.ClienteConSesionAsync();
        var nombre = Nombre("Obra");
        var id = await IdAsync(await cliente.PostAsJsonAsync("/api/obras-sociales", new { nombre }));

        Assert.Equal(HttpStatusCode.Conflict, (await cliente.PostAsJsonAsync("/api/obras-sociales", new { nombre = nombre.ToUpperInvariant() })).StatusCode);

        await IdAsync(await cliente.PostAsJsonAsync($"/api/obras-sociales/{id}/planes", new { nombre = "Azul", edadMinima = 8, edadMaxima = 18 }));
        Assert.Equal(HttpStatusCode.BadRequest, (await cliente.PostAsJsonAsync($"/api/obras-sociales/{id}/planes", new { nombre = "azul" })).StatusCode);

        var practica = await IdAsync(await cliente.PostAsJsonAsync($"/api/obras-sociales/{id}/prestaciones", new { codigo = "06.01", descripcion = "Consulta" }));
        Assert.Equal(HttpStatusCode.Conflict, (await cliente.PostAsJsonAsync($"/api/obras-sociales/{id}/prestaciones", new { codigo = "06.01", descripcion = "Otra" })).StatusCode);
        Assert.Equal(HttpStatusCode.NoContent, (await cliente.PutAsJsonAsync($"/api/obras-sociales/{id}/prestaciones/{practica}",
            new { codigo = "06.01", descripcion = "Consulta de ortodoncia", activa = true })).StatusCode);

        var practicas = await cliente.GetFromJsonAsync<List<Practica>>($"/api/obras-sociales/{id}/prestaciones");
        Assert.Equal("Consulta de ortodoncia", practicas!.Single().Descripcion);
        Assert.Equal(HttpStatusCode.NotFound, (await cliente.GetAsync("/api/obras-sociales/999999/prestaciones")).StatusCode);
    }

    [FactConBase]
    public async Task Importa_la_planilla_y_la_copia_en_una_lista_nueva()
    {
        var (cliente, usuaria) = await api.ClienteConSesionAsync();
        var id = await IdAsync(await cliente.PostAsJsonAsync("/api/obras-sociales", new { nombre = Nombre("Planilla") }));
        foreach (var plan in new[] { "Azul", "Blanco", "Oro" })
            await IdAsync(await cliente.PostAsJsonAsync($"/api/obras-sociales/{id}/planes", new { nombre = plan }));

        var archivo = Planilla(
            ["Aranceles de prueba"],
            ["Cod.", "Detalle", "AZUL / BLANCO", "ORO"],
            ["06.01", "Consulta", "1000.5", "1200"],
            ["06.03.01", "Cuota 1", "2000", null]);

        var r = await cliente.PostAsync($"/api/obras-sociales/{id}/listas/importar", Formulario(archivo, "Lista 1", "2030-01-01"));
        Assert.Equal(HttpStatusCode.OK, r.StatusCode);
        var importacion = (await r.Content.ReadFromJsonAsync<Importacion>())!;
        Assert.Equal((2, 2, 5), (importacion.Prestaciones, importacion.PrestacionesNuevas, importacion.Valores));

        // La misma fecha de vigencia no se puede cargar dos veces.
        r = await cliente.PostAsync($"/api/obras-sociales/{id}/listas/importar", Formulario(archivo, "Lista 1 bis", "2030-01-01"));
        Assert.Equal(HttpStatusCode.Conflict, r.StatusCode);

        // Una lista nueva que arranca como copia de la anterior y se corrige a mano.
        var nueva = await IdAsync(await cliente.PostAsJsonAsync($"/api/obras-sociales/{id}/listas",
            new { nombre = "Lista 2", vigenteDesde = "2030-03-01", copiarDe = importacion.IdLista }));
        var detalle = (await cliente.GetFromJsonAsync<DetalleLista>($"/api/obras-sociales/{id}/listas/{nueva}"))!;
        var consulta = detalle.Filas.Single(f => f.Codigo == "06.01");
        var oro = detalle.Filas.SelectMany(f => f.Importes).First(i => i.Value == 1200m).Key;
        Assert.Equal(3, consulta.Importes.Count);

        Assert.Equal(HttpStatusCode.NoContent, (await cliente.PutAsJsonAsync($"/api/obras-sociales/{id}/listas/{nueva}/importe",
            new { idPrestacion = consulta.IdPrestacion, idPlan = oro, importe = 1300 })).StatusCode);
        Assert.Equal(HttpStatusCode.NoContent, (await cliente.PutAsJsonAsync($"/api/obras-sociales/{id}/listas/{nueva}/importe",
            new { idPrestacion = consulta.IdPrestacion, idPlan = oro, importe = (decimal?)null })).StatusCode);

        var listas = (await cliente.GetFromJsonAsync<List<Lista>>($"/api/obras-sociales/{id}/listas"))!;
        Assert.Equal(["Lista 2", "Lista 1"], listas.Select(l => l.Nombre));
        Assert.Equal([4, 5], listas.Select(l => l.CantidadValores));
        Assert.Equal(usuaria.Nombre, listas[0].CargadaPor);

        // La anterior no cambió: cada mes se liquida con los valores que regían.
        var anterior = (await cliente.GetFromJsonAsync<DetalleLista>($"/api/obras-sociales/{id}/listas/{importacion.IdLista}"))!;
        Assert.Equal(1200m, anterior.Filas.Single(f => f.Codigo == "06.01").Importes[oro]);

        Assert.Equal(HttpStatusCode.NoContent, (await cliente.DeleteAsync($"/api/obras-sociales/{id}/listas/{nueva}")).StatusCode);
        Assert.Equal(0, await api.EscalarSqlAsync<int>($"SELECT COUNT(*) FROM Arancel WHERE IdLista = {nueva}"));
    }

    [FactConBase]
    public async Task La_planilla_con_un_plan_desconocido_o_que_no_es_excel_se_rechaza()
    {
        var (cliente, _) = await api.ClienteConSesionAsync();
        var id = await IdAsync(await cliente.PostAsJsonAsync("/api/obras-sociales", new { nombre = Nombre("Rechazo") }));

        var r = await cliente.PostAsync($"/api/obras-sociales/{id}/listas/importar",
            Formulario(Planilla(["Cod.", "Detalle", "Violeta"], ["06.01", "Consulta", "10"]), "Lista", "2030-01-01"));
        Assert.Equal(HttpStatusCode.BadRequest, r.StatusCode);
        Assert.Contains("Violeta", await r.Content.ReadAsStringAsync());

        r = await cliente.PostAsync($"/api/obras-sociales/{id}/listas/importar", Formulario("hola"u8.ToArray(), "Lista", "2030-01-01"));
        Assert.Equal(HttpStatusCode.BadRequest, r.StatusCode);
        Assert.Contains("no es una planilla", await r.Content.ReadAsStringAsync());
        Assert.Equal(0, await api.EscalarSqlAsync<int>($"SELECT COUNT(*) FROM ListaArancel WHERE IdObraSocial = {id}"));
    }
}
