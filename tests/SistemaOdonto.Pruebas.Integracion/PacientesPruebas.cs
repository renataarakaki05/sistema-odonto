using System.Net;
using System.Net.Http.Json;
using System.Text.Json;

namespace SistemaOdonto.Pruebas.Integracion;

[Collection(ColeccionApi.Nombre)]
public class PacientesPruebas(ApiConBase api)
{
    private record Creado(int Id);
    private record Resumen(int Id, string Apellido, string Nombre, string Dni, string? ObraSocial, int CantidadAlertas, decimal Deuda, bool DeudaVencida);
    private record Antecedente(int Id, string Tipo, string Descripcion, bool EsAlerta, string RegistradoPor);
    private record Datos(string Nombre, string Apellido, string Dni, int? IdObraSocial, string? NumeroAfiliado, int? IdPlan, DateOnly? FechaNacimiento);
    private record Detalle(int Id, Datos Datos, string? ObraSocial, string? Plan, List<Antecedente> Antecedentes, decimal Deuda, bool DeudaVencida);

    // DNI único por prueba: todas comparten la misma base.
    private static string DniNuevo() => Random.Shared.NextInt64(10_000_000, 99_999_999).ToString();

    /// <summary>OSDE la carga la migración 15; sus planes no, así que el paciente de prueba va sin plan.</summary>
    private Task<int> OsdeAsync() => api.EscalarSqlAsync<int>("SELECT IdObraSocial FROM ObraSocial WHERE Nombre = 'OSDE'");

    private static object Paciente(string dni, string apellido = "Gómez", int? idObraSocial = null, string? afiliado = null, int? idPlan = null) => new
    {
        nombre = "Lucía",
        apellido,
        dni,
        fechaNacimiento = "1990-05-20",
        telefono = "11 5555-5555",
        idObraSocial,
        numeroAfiliado = afiliado,
        idPlan,
    };

    private static async Task<int> CrearAsync(HttpClient cliente, object paciente)
    {
        var r = await cliente.PostAsJsonAsync("/api/pacientes", paciente);
        Assert.Equal(HttpStatusCode.Created, r.StatusCode);
        return (await r.Content.ReadFromJsonAsync<Creado>())!.Id;
    }

    private static async Task<Dictionary<string, string[]>> ErroresAsync(HttpResponseMessage r)
    {
        using var json = JsonDocument.Parse(await r.Content.ReadAsStringAsync());
        return json.RootElement.GetProperty("errors").Deserialize<Dictionary<string, string[]>>()!;
    }

    [FactConBase]
    public async Task Sin_sesion_no_se_ven_pacientes()
    {
        var cliente = api.CreateClient();
        Assert.Equal(HttpStatusCode.Unauthorized, (await cliente.GetAsync("/api/pacientes")).StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized, (await cliente.PostAsJsonAsync("/api/pacientes", Paciente(DniNuevo()))).StatusCode);
    }

    [FactConBase]
    public async Task Alta_consulta_y_edicion()
    {
        var (cliente, _) = await api.ClienteConSesionAsync();
        var dni = DniNuevo();
        var osde = await OsdeAsync();
        var id = await CrearAsync(cliente, Paciente($"{dni[..2]}.{dni[2..5]}.{dni[5..]}", idObraSocial: osde, afiliado: "123"));

        var detalle = await cliente.GetFromJsonAsync<Detalle>($"/api/pacientes/{id}");
        Assert.Equal(dni, detalle!.Datos.Dni);
        Assert.Equal(new DateOnly(1990, 5, 20), detalle.Datos.FechaNacimiento);
        Assert.Equal((osde, "OSDE", "123"), (detalle.Datos.IdObraSocial!.Value, detalle.ObraSocial!, detalle.Datos.NumeroAfiliado!));
        Assert.Equal(0m, detalle.Deuda);
        var resumen = (await cliente.GetFromJsonAsync<List<Resumen>>($"/api/pacientes?buscar={dni}"))!.Single();
        Assert.Equal("OSDE", resumen.ObraSocial);

        var r = await cliente.PutAsJsonAsync($"/api/pacientes/{id}", Paciente(dni, apellido: "Gómez Paz"));
        Assert.Equal(HttpStatusCode.NoContent, r.StatusCode);
        detalle = await cliente.GetFromJsonAsync<Detalle>($"/api/pacientes/{id}");
        Assert.Equal("Gómez Paz", detalle!.Datos.Apellido);
        Assert.Null(detalle.Datos.IdObraSocial);
        Assert.Null(detalle.ObraSocial);
    }

    [FactConBase]
    public async Task El_plan_tiene_que_ser_de_la_obra_social_elegida()
    {
        var (cliente, _) = await api.ClienteConSesionAsync();
        var osde = await OsdeAsync();
        var planGaleno = await api.EscalarSqlAsync<int>(
            "SELECT p.IdPlan FROM PlanObraSocial p JOIN ObraSocial o ON o.IdObraSocial = p.IdObraSocial WHERE o.Nombre = 'Galeno' AND p.Nombre = 'Azul'");

        var r = await cliente.PostAsJsonAsync("/api/pacientes", Paciente(DniNuevo(), idObraSocial: osde, idPlan: planGaleno));
        Assert.Equal(HttpStatusCode.BadRequest, r.StatusCode);
        Assert.Equal(["idPlan"], (await ErroresAsync(r)).Keys);

        var galeno = await api.EscalarSqlAsync<int>("SELECT IdObraSocial FROM ObraSocial WHERE Nombre = 'Galeno'");
        var id = await CrearAsync(cliente, Paciente(DniNuevo(), idObraSocial: galeno, afiliado: "9", idPlan: planGaleno));
        var detalle = await cliente.GetFromJsonAsync<Detalle>($"/api/pacientes/{id}");
        Assert.Equal(("Galeno", "Azul"), (detalle!.ObraSocial, detalle.Plan));
    }

    [FactConBase]
    public async Task Busca_por_parte_del_apellido_nombre_o_DNI()
    {
        var (cliente, _) = await api.ClienteConSesionAsync();
        var apellido = "Zzbusqueda" + Random.Shared.Next(1000, 9999);
        var dni = DniNuevo();
        var id = await CrearAsync(cliente, Paciente(dni, apellido: apellido));

        foreach (var texto in new[] { apellido[2..8], $"lucía {apellido.ToUpperInvariant()}", $"LUCIA {apellido}", dni[..5] })
        {
            var resultados = await cliente.GetFromJsonAsync<List<Resumen>>($"/api/pacientes?buscar={Uri.EscapeDataString(texto)}");
            Assert.Contains(resultados!, p => p.Id == id);
        }

        var ninguno = await cliente.GetFromJsonAsync<List<Resumen>>($"/api/pacientes?buscar={apellido}+noexiste");
        Assert.Empty(ninguno!);
    }

    [FactConBase]
    public async Task DNI_repetido_da_conflicto_aunque_se_escriba_distinto()
    {
        var (cliente, _) = await api.ClienteConSesionAsync();
        var dni = DniNuevo();
        var id = await CrearAsync(cliente, Paciente(dni));

        var repetido = await cliente.PostAsJsonAsync("/api/pacientes", Paciente($"{dni[..2]} {dni[2..]}"));
        Assert.Equal(HttpStatusCode.Conflict, repetido.StatusCode);
        Assert.Contains("dni", (await ErroresAsync(repetido)).Keys);

        // Editar sin cambiar el DNI no choca consigo mismo.
        Assert.Equal(HttpStatusCode.NoContent, (await cliente.PutAsJsonAsync($"/api/pacientes/{id}", Paciente(dni))).StatusCode);
    }

    [FactConBase]
    public async Task Datos_invalidos_devuelven_los_errores_por_campo()
    {
        var (cliente, _) = await api.ClienteConSesionAsync();
        var r = await cliente.PostAsJsonAsync("/api/pacientes", new { nombre = "", apellido = "X", dni = DniNuevo(), email = "mal", idObraSocial = 999999 });

        Assert.Equal(HttpStatusCode.BadRequest, r.StatusCode);
        Assert.Equal(["email", "nombre"], (await ErroresAsync(r)).Keys.Order());
    }

    [FactConBase]
    public async Task Paciente_inexistente_da_404()
    {
        var (cliente, _) = await api.ClienteConSesionAsync();
        Assert.Equal(HttpStatusCode.NotFound, (await cliente.GetAsync("/api/pacientes/999999")).StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, (await cliente.PutAsJsonAsync("/api/pacientes/999999", Paciente(DniNuevo()))).StatusCode);
    }

    [FactConBase]
    public async Task Antecedentes_alertas_primero_y_baja_con_registro()
    {
        var (cliente, usuaria) = await api.ClienteConSesionAsync();
        var dni = DniNuevo();
        var id = await CrearAsync(cliente, Paciente(dni));

        await cliente.PostAsJsonAsync($"/api/pacientes/{id}/antecedentes", new { tipo = "Medicacion", descripcion = "Enalapril", esAlerta = false });
        var r = await cliente.PostAsJsonAsync($"/api/pacientes/{id}/antecedentes", new { tipo = "Alergia", descripcion = "Penicilina", esAlerta = true });
        var idAlergia = (await r.Content.ReadFromJsonAsync<Creado>())!.Id;

        var detalle = await cliente.GetFromJsonAsync<Detalle>($"/api/pacientes/{id}");
        Assert.Equal(["Penicilina", "Enalapril"], detalle!.Antecedentes.Select(a => a.Descripcion));
        Assert.Equal(usuaria.Nombre, detalle.Antecedentes[0].RegistradoPor);
        var resumen = (await cliente.GetFromJsonAsync<List<Resumen>>($"/api/pacientes?buscar={dni}"))!.Single();
        Assert.Equal(1, resumen.CantidadAlertas);

        Assert.Equal(HttpStatusCode.NoContent, (await cliente.DeleteAsync($"/api/pacientes/{id}/antecedentes/{idAlergia}")).StatusCode);
        Assert.Equal(HttpStatusCode.BadRequest, (await cliente.DeleteAsync($"/api/pacientes/{id}/antecedentes/{idAlergia}")).StatusCode);

        detalle = await cliente.GetFromJsonAsync<Detalle>($"/api/pacientes/{id}");
        Assert.Equal(["Enalapril"], detalle!.Antecedentes.Select(a => a.Descripcion));

        // La baja es lógica: el registro sigue en la base con la usuaria que lo dio de baja.
        var baja = await api.EscalarSqlAsync<int>($"SELECT IdUsuarioBaja FROM AntecedentePaciente WHERE IdAntecedente = {idAlergia}");
        Assert.Equal(usuaria.IdUsuario, baja);
    }

    [FactConBase]
    public async Task Antecedente_de_otro_paciente_da_404()
    {
        var (cliente, _) = await api.ClienteConSesionAsync();
        var id1 = await CrearAsync(cliente, Paciente(DniNuevo()));
        var id2 = await CrearAsync(cliente, Paciente(DniNuevo()));
        var r = await cliente.PostAsJsonAsync($"/api/pacientes/{id1}/antecedentes", new { tipo = "Alergia", descripcion = "Látex", esAlerta = true });
        var idAntecedente = (await r.Content.ReadFromJsonAsync<Creado>())!.Id;

        Assert.Equal(HttpStatusCode.NotFound, (await cliente.DeleteAsync($"/api/pacientes/{id2}/antecedentes/{idAntecedente}")).StatusCode);
    }

    [FactConBase]
    public async Task Muestra_la_deuda_y_si_esta_vencida()
    {
        var (cliente, usuaria) = await api.ClienteConSesionAsync();
        var dni = DniNuevo();
        var id = await CrearAsync(cliente, Paciente(dni));

        await api.EjecutarSqlAsync($"""
            EXEC sp_set_session_context 'IdUsuario', {usuaria.IdUsuario};
            INSERT INTO Cargo (IdPaciente, IdUsuarioCreador, Descripcion, Importe, FechaCargo)
            VALUES ({id}, {usuaria.IdUsuario}, 'Consulta', 15000, DATEADD(DAY, -10, SYSDATETIME()));
            """);

        var detalle = await cliente.GetFromJsonAsync<Detalle>($"/api/pacientes/{id}");
        Assert.Equal(15000m, detalle!.Deuda);
        Assert.True(detalle.DeudaVencida);
        var resumen = (await cliente.GetFromJsonAsync<List<Resumen>>($"/api/pacientes?buscar={dni}"))!.Single();
        Assert.True(resumen.DeudaVencida);
    }
}
