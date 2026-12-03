using System.Net;
using System.Net.Http.Json;
using SistemaOdonto.Aplicacion;
using SistemaOdonto.Dominio.Usuarios;

namespace SistemaOdonto.Pruebas.Integracion;

/// <summary>Historia clínica contra la base real: el turno se confirma, la regla del mismo día y el cargo desde la consulta.</summary>
[Collection(ColeccionApi.Nombre)]
public class ConsultasPruebas(ApiConBase api)
{
    private record Creado(int Id);
    private record Aclaracion(string Texto, string Autora);
    private record CargoDeConsulta(int Id, string Descripcion, decimal Importe);
    private record Consulta(int Id, int? IdTurno, string Odontologa, List<string> Trabajos, string? Evolucion, DateOnly? ProximoControl,
        string RegistradaPor, bool Editable, List<Aclaracion> Aclaraciones, string EstadoCobro, string? MotivoSinCargo,
        List<CargoDeConsulta> Cargos, string ConceptoSugerido);
    private record Turno(int Id, bool AtencionConfirmada, int? IdConsulta);
    private record SinCobrar(int IdConsulta, int IdPaciente, string Concepto);
    private record CargoCuenta(int Id, string Descripcion, decimal Importe, string Estado);
    private record Cuenta(decimal Deuda, List<CargoCuenta> Cargos);

    private static readonly DateOnly Hoy = HoraArgentina.Hoy(TimeProvider.System);

    private async Task<(HttpClient Cliente, int IdOdontologa, int IdPaciente)> PrepararAsync()
    {
        var (cliente, _) = await api.ClienteConSesionAsync();
        var odontologa = await api.CrearUsuariaAsync("clave-de-prueba-larga", Roles.Odontologa);
        var r = await cliente.PostAsJsonAsync("/api/pacientes", new
        {
            nombre = "Consulta",
            apellido = "Prueba",
            dni = Random.Shared.NextInt64(10_000_000, 99_999_999).ToString(),
        });
        r.EnsureSuccessStatusCode();
        return (cliente, odontologa.IdUsuario, (await r.Content.ReadFromJsonAsync<Creado>())!.Id);
    }

    /// <summary>Turno de hoy a las 0:10 (el mismo día se puede dar aunque la hora haya pasado).</summary>
    private static async Task<int> TurnoDeHoyAsync(HttpClient c, int idPaciente, int idOdontologa, bool llego = true)
    {
        var h = await c.PostAsJsonAsync("/api/agenda/disponibilidad",
            new { idOdontologa, fecha = Hoy, desde = "00:00", hasta = "23:59", estado = "Disponible", semanas = 1 });
        Assert.Equal(HttpStatusCode.Created, h.StatusCode);
        var r = await c.PostAsJsonAsync("/api/turnos",
            new { idPaciente, idOdontologa, inicio = Hoy.ToDateTime(new TimeOnly(0, 10)), duracionMinutos = 30, esSobreturno = false });
        Assert.Equal(HttpStatusCode.Created, r.StatusCode);
        var id = (await r.Content.ReadFromJsonAsync<Creado>())!.Id;
        if (llego)
            Assert.Equal(HttpStatusCode.NoContent, (await c.PutAsJsonAsync($"/api/turnos/{id}/asistencia", new { estado = "Presente" })).StatusCode);
        return id;
    }

    private static Task<HttpResponseMessage> EscribirAsync(HttpClient c, int idPaciente, object consulta) =>
        c.PostAsJsonAsync($"/api/pacientes/{idPaciente}/consultas", consulta);

    private static async Task<int> ConsultaAsync(HttpClient c, int idPaciente, object consulta)
    {
        var r = await EscribirAsync(c, idPaciente, consulta);
        Assert.Equal(HttpStatusCode.Created, r.StatusCode);
        return (await r.Content.ReadFromJsonAsync<Creado>())!.Id;
    }

    private static async Task<List<Consulta>> HistoriaAsync(HttpClient c, int idPaciente) =>
        (await c.GetFromJsonAsync<List<Consulta>>($"/api/pacientes/{idPaciente}/consultas"))!;

    [FactConBase]
    public async Task Sin_sesion_no_se_ve_la_historia()
    {
        var cliente = api.CreateClient();
        Assert.Equal(HttpStatusCode.Unauthorized, (await cliente.GetAsync("/api/pacientes/1/consultas")).StatusCode);
    }

    [FactConBase]
    public async Task La_consulta_del_turno_confirma_la_atencion_y_queda_en_la_historia()
    {
        var (c, odontologa, paciente) = await PrepararAsync();
        var turno = await TurnoDeHoyAsync(c, paciente, odontologa);

        var id = await ConsultaAsync(c, paciente, new
        {
            idTurno = turno,
            motivo = "Control mensual",
            trabajos = new[] { "Cambio de arco superior", " ", "Ligaduras" },
            evolucion = "Buena higiene.",
            proximoControl = Hoy.AddDays(30),
        });

        var t = await c.GetFromJsonAsync<Turno>($"/api/turnos/{turno}");
        Assert.True(t!.AtencionConfirmada);
        Assert.Equal(id, t.IdConsulta);

        var consulta = Assert.Single(await HistoriaAsync(c, paciente));
        Assert.Equal(["Cambio de arco superior", "Ligaduras"], consulta.Trabajos);
        Assert.True(consulta.Editable);
        Assert.Equal("Pendiente", consulta.EstadoCobro);
        Assert.Equal("Cambio de arco superior, Ligaduras", consulta.ConceptoSugerido);
        Assert.Equal(Hoy.AddDays(30), consulta.ProximoControl);

        // Una sola consulta por turno.
        Assert.Equal(HttpStatusCode.Conflict, (await EscribirAsync(c, paciente, new { idTurno = turno, evolucion = "Otra" })).StatusCode);
    }

    [FactConBase]
    public async Task Sin_llegada_ni_contenido_no_se_registra()
    {
        var (c, odontologa, paciente) = await PrepararAsync();
        var turno = await TurnoDeHoyAsync(c, paciente, odontologa, llego: false);

        Assert.Equal(HttpStatusCode.BadRequest, (await EscribirAsync(c, paciente, new { idTurno = turno, evolucion = "Nada" })).StatusCode);
        Assert.Equal(HttpStatusCode.BadRequest, (await EscribirAsync(c, paciente, new { idOdontologa = odontologa, motivo = "Solo motivo" })).StatusCode);
        // Sin turno, la recepcionista tiene que indicar quién atendió.
        Assert.Equal(HttpStatusCode.BadRequest, (await EscribirAsync(c, paciente, new { evolucion = "Urgencia" })).StatusCode);
        await ConsultaAsync(c, paciente, new { idOdontologa = odontologa, evolucion = "Urgencia: bracket despegado" });
    }

    [FactConBase]
    public async Task Se_corrige_el_mismo_dia_y_despues_solo_se_aclara()
    {
        var (c, odontologa, paciente) = await PrepararAsync();
        var id = await ConsultaAsync(c, paciente, new { idOdontologa = odontologa, trabajos = new[] { "Cambio de arco" } });

        Assert.Equal(HttpStatusCode.NoContent, (await c.PutAsJsonAsync($"/api/pacientes/{paciente}/consultas/{id}",
            new { idOdontologa = odontologa, trabajos = new[] { "Cambio de arco superior", "Ligaduras" }, evolucion = "Bien" })).StatusCode);
        Assert.Equal(["Cambio de arco superior", "Ligaduras"], (await HistoriaAsync(c, paciente)).Single().Trabajos);

        // Pasa a ser de ayer (escrita ayer): ya no se corrige.
        await api.EscalarSqlAsync<int>($"UPDATE Consulta SET FechaHoraRegistro = DATEADD(DAY, -1, FechaHoraRegistro) WHERE IdConsulta = {id}; SELECT 1");
        Assert.False((await HistoriaAsync(c, paciente)).Single().Editable);
        Assert.Equal(HttpStatusCode.BadRequest, (await c.PutAsJsonAsync($"/api/pacientes/{paciente}/consultas/{id}",
            new { idOdontologa = odontologa, evolucion = "Cambiado" })).StatusCode);

        Assert.Equal(HttpStatusCode.NoContent, (await c.PostAsJsonAsync($"/api/pacientes/{paciente}/consultas/{id}/aclaraciones",
            new { texto = "El arco era 0.018" })).StatusCode);
        var consulta = (await HistoriaAsync(c, paciente)).Single();
        Assert.Equal("Bien", consulta.Evolucion);
        Assert.Equal("El arco era 0.018", Assert.Single(consulta.Aclaraciones).Texto);
    }

    [FactConBase]
    public async Task Recepcion_genera_el_cargo_o_marca_que_no_se_cobra()
    {
        var (c, odontologa, paciente) = await PrepararAsync();
        var cobrar = await ConsultaAsync(c, paciente, new { idOdontologa = odontologa, trabajos = new[] { "Control" } });
        var noCobrar = await ConsultaAsync(c, paciente, new { idOdontologa = odontologa, evolucion = "Control de OSDE" });

        var pendientes = (await c.GetFromJsonAsync<List<SinCobrar>>("/api/consultas/sin-cobrar"))!.Where(s => s.IdPaciente == paciente).ToList();
        Assert.Equal(2, pendientes.Count);

        var r = await c.PostAsJsonAsync($"/api/pacientes/{paciente}/consultas/{cobrar}/cargo", new { descripcion = "Control", importe = 15000 });
        Assert.Equal(HttpStatusCode.Created, r.StatusCode);
        Assert.Equal(15000, (await c.GetFromJsonAsync<Cuenta>($"/api/pacientes/{paciente}/cuenta"))!.Deuda);

        Assert.Equal(HttpStatusCode.BadRequest, (await c.PutAsJsonAsync($"/api/pacientes/{paciente}/consultas/{noCobrar}/sin-cargo", new { motivo = " " })).StatusCode);
        Assert.Equal(HttpStatusCode.NoContent, (await c.PutAsJsonAsync($"/api/pacientes/{paciente}/consultas/{noCobrar}/sin-cargo", new { motivo = "Cubre OSDE" })).StatusCode);
        // Marcada como que no se cobra: no se le genera cargo sin deshacerlo.
        Assert.Equal(HttpStatusCode.BadRequest, (await c.PostAsJsonAsync($"/api/pacientes/{paciente}/consultas/{noCobrar}/cargo", new { descripcion = "x", importe = 1 })).StatusCode);
        // Y la que ya tiene cargo no se marca como "no se cobra".
        Assert.Equal(HttpStatusCode.BadRequest, (await c.PutAsJsonAsync($"/api/pacientes/{paciente}/consultas/{cobrar}/sin-cargo", new { motivo = "x" })).StatusCode);

        var historia = await HistoriaAsync(c, paciente);
        Assert.Equal("ConCargo", historia.Single(h => h.Id == cobrar).EstadoCobro);
        Assert.Equal(15000, Assert.Single(historia.Single(h => h.Id == cobrar).Cargos).Importe);
        Assert.Equal("Cubre OSDE", historia.Single(h => h.Id == noCobrar).MotivoSinCargo);
        Assert.DoesNotContain((await c.GetFromJsonAsync<List<SinCobrar>>("/api/consultas/sin-cobrar"))!, s => s.IdPaciente == paciente);

        Assert.Equal(HttpStatusCode.NoContent, (await c.DeleteAsync($"/api/pacientes/{paciente}/consultas/{noCobrar}/sin-cargo")).StatusCode);
        Assert.Equal("Pendiente", (await HistoriaAsync(c, paciente)).Single(h => h.Id == noCobrar).EstadoCobro);
    }
}
