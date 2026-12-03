using System.Net;
using System.Net.Http.Json;
using System.Text.Json;
using SistemaOdonto.Aplicacion;
using SistemaOdonto.Dominio.Usuarios;

namespace SistemaOdonto.Pruebas.Integracion;

/// <summary>
/// Turnos y horarios contra la base real: acá se ven los triggers (superposición, disponibilidad,
/// deuda, historial con la usuaria de la sesión). Cada prueba usa su propia odontóloga, así no
/// chocan entre sí aunque compartan la base.
/// </summary>
[Collection(ColeccionApi.Nombre)]
public class AgendaPruebas(ApiConBase api)
{
    private record Creado(int Id);
    private record CreadosVarios(List<int> Ids);
    private record Turno(int Id, int IdPaciente, string Paciente, int IdOdontologa, DateTime Inicio, DateTime Fin,
        string EstadoTurno, string EstadoAsistencia, DateTime? HoraLlegada, bool AtencionConfirmada, bool EsSobreturno,
        bool TieneConflictoHorario, string? MotivoCancelacion, bool DeudaVencida);
    private record Disponibilidad(int Id, int IdOdontologa, DateTime Inicio, DateTime Fin, string Estado);
    private record Agenda(List<Disponibilidad> Disponibilidades, List<Turno> Turnos);

    private static readonly DateOnly Hoy = HoraArgentina.Hoy(TimeProvider.System);

    /// <summary>Un martes de dentro de dos semanas o más (los días de atención del consultorio).</summary>
    private static readonly DateOnly Martes = Hoy.AddDays(((int)DayOfWeek.Tuesday - (int)Hoy.DayOfWeek + 7) % 7 + 14);

    private static DateTime A(DateOnly dia, int hora, int minuto = 0) => dia.ToDateTime(new TimeOnly(hora, minuto));

    private async Task<(HttpClient Cliente, Usuario Recepcionista, int IdOdontologa, int IdPaciente)> PrepararAsync()
    {
        var (cliente, recepcionista) = await api.ClienteConSesionAsync();
        var odontologa = await api.CrearUsuariaAsync("clave-de-prueba-larga", Roles.Odontologa);
        var r = await cliente.PostAsJsonAsync("/api/pacientes", new
        {
            nombre = "Turno",
            apellido = "Prueba",
            dni = Random.Shared.NextInt64(10_000_000, 99_999_999).ToString(),
        });
        r.EnsureSuccessStatusCode();
        var idPaciente = (await r.Content.ReadFromJsonAsync<Creado>())!.Id;
        return (cliente, recepcionista, odontologa.IdUsuario, idPaciente);
    }

    private static async Task<List<int>> HabilitarAsync(HttpClient c, int idOdontologa, DateOnly fecha, string desde = "06:00", string hasta = "14:00",
        string estado = "Disponible", int semanas = 1)
    {
        var r = await c.PostAsJsonAsync("/api/agenda/disponibilidad", new { idOdontologa, fecha, desde, hasta, estado, semanas });
        Assert.Equal(HttpStatusCode.Created, r.StatusCode);
        return (await r.Content.ReadFromJsonAsync<CreadosVarios>())!.Ids;
    }

    private static Task<HttpResponseMessage> PedirTurnoAsync(HttpClient c, int idPaciente, int idOdontologa, DateTime inicio,
        int duracionMinutos = 30, bool esSobreturno = false) =>
        c.PostAsJsonAsync("/api/turnos", new { idPaciente, idOdontologa, inicio, duracionMinutos, esSobreturno });

    private static async Task<int> DarTurnoAsync(HttpClient c, int idPaciente, int idOdontologa, DateTime inicio, int duracionMinutos = 30)
    {
        var r = await PedirTurnoAsync(c, idPaciente, idOdontologa, inicio, duracionMinutos);
        Assert.Equal(HttpStatusCode.Created, r.StatusCode);
        return (await r.Content.ReadFromJsonAsync<Creado>())!.Id;
    }

    private static async Task<Agenda> AgendaAsync(HttpClient c, DateOnly desde, DateOnly hasta) =>
        (await c.GetFromJsonAsync<Agenda>($"/api/agenda?desde={desde:yyyy-MM-dd}&hasta={hasta:yyyy-MM-dd}"))!;

    private static async Task<string> CampoConErrorAsync(HttpResponseMessage r)
    {
        using var json = JsonDocument.Parse(await r.Content.ReadAsStringAsync());
        return json.RootElement.GetProperty("errors").EnumerateObject().Single().Name;
    }

    [FactConBase]
    public async Task Sin_sesion_no_se_ve_la_agenda()
    {
        var cliente = api.CreateClient();
        Assert.Equal(HttpStatusCode.Unauthorized, (await cliente.GetAsync($"/api/agenda?desde={Martes:yyyy-MM-dd}&hasta={Martes:yyyy-MM-dd}")).StatusCode);
    }

    [FactConBase]
    public async Task Horario_semanal_y_turnos_con_sus_reglas()
    {
        var (c, recepcionista, odontologa, paciente) = await PrepararAsync();
        Assert.Equal(2, (await HabilitarAsync(c, odontologa, Martes, semanas: 2)).Count);

        var id = await DarTurnoAsync(c, paciente, odontologa, A(Martes, 9));
        var cementado = await DarTurnoAsync(c, paciente, odontologa, A(Martes, 10), duracionMinutos: 60);

        // Se superpone con el de las 9: rechazado, salvo como sobreturno.
        var superpuesto = await PedirTurnoAsync(c, paciente, odontologa, A(Martes, 9, 15));
        Assert.Equal(HttpStatusCode.Conflict, superpuesto.StatusCode);
        Assert.Equal("inicio", await CampoConErrorAsync(superpuesto));
        Assert.Equal(HttpStatusCode.Created, (await PedirTurnoAsync(c, paciente, odontologa, A(Martes, 9, 15), esSobreturno: true)).StatusCode);

        // Fuera del horario (termina 14:30) y un día sin atención.
        Assert.Equal(HttpStatusCode.Conflict, (await PedirTurnoAsync(c, paciente, odontologa, A(Martes, 14))).StatusCode);
        Assert.Equal(HttpStatusCode.Conflict, (await PedirTurnoAsync(c, paciente, odontologa, A(Martes.AddDays(1), 9))).StatusCode);
        // La segunda semana también quedó habilitada.
        Assert.Equal(HttpStatusCode.Created, (await PedirTurnoAsync(c, paciente, odontologa, A(Martes.AddDays(7), 9))).StatusCode);

        var agenda = await AgendaAsync(c, Martes, Martes.AddDays(6));
        var mios = agenda.Turnos.Where(t => t.IdOdontologa == odontologa).ToList();
        Assert.Equal([A(Martes, 9), A(Martes, 9, 15), A(Martes, 10)], mios.Select(t => t.Inicio));
        Assert.Equal(A(Martes, 11), mios.Single(t => t.Id == cementado).Fin);
        Assert.Equal("Prueba, Turno", mios[0].Paciente);
        Assert.Single(agenda.Disponibilidades, d => d.IdOdontologa == odontologa);

        // El historial lo escribe un trigger con la usuaria de la sesión.
        Assert.Equal(recepcionista.IdUsuario,
            await api.EscalarSqlAsync<int>($"SELECT IdUsuario FROM HistorialTurno WHERE IdTurno = {id} AND TipoCambio = 'Creacion'"));
    }

    [FactConBase]
    public async Task Cada_usuaria_queda_registrada_en_el_historial()
    {
        var (c, recepcionista, odontologa, paciente) = await PrepararAsync();
        var (otra, otraUsuaria) = await api.ClienteConSesionAsync();
        await HabilitarAsync(c, odontologa, Martes);
        var id = await DarTurnoAsync(c, paciente, odontologa, A(Martes, 8));

        Assert.Equal(HttpStatusCode.NoContent,
            (await otra.PutAsJsonAsync($"/api/turnos/{id}/horario", new { inicio = A(Martes, 11), duracionMinutos = 30 })).StatusCode);

        var cambio = await api.EscalarSqlAsync<int>(
            $"SELECT IdUsuario FROM HistorialTurno WHERE IdTurno = {id} AND TipoCambio = 'Cambio de horario'");
        Assert.Equal(otraUsuaria.IdUsuario, cambio);
        Assert.NotEqual(recepcionista.IdUsuario, cambio);
    }

    [FactConBase]
    public async Task Horario_bloqueado_no_admite_turnos()
    {
        var (c, _, odontologa, paciente) = await PrepararAsync();
        await HabilitarAsync(c, odontologa, Martes);
        await HabilitarAsync(c, odontologa, Martes, "10:00", "12:00", "Bloqueada");

        Assert.Equal(HttpStatusCode.Conflict, (await PedirTurnoAsync(c, paciente, odontologa, A(Martes, 11))).StatusCode);
        Assert.Equal(HttpStatusCode.Created, (await PedirTurnoAsync(c, paciente, odontologa, A(Martes, 12))).StatusCode);
    }

    [FactConBase]
    public async Task Horarios_disponibles_superpuestos_se_rechazan()
    {
        var (c, _, odontologa, _) = await PrepararAsync();
        await HabilitarAsync(c, odontologa, Martes);
        var r = await c.PostAsJsonAsync("/api/agenda/disponibilidad",
            new { idOdontologa = odontologa, fecha = Martes, desde = "13:00", hasta = "16:00", estado = "Disponible", semanas = 1 });
        Assert.Equal(HttpStatusCode.Conflict, r.StatusCode);
    }

    [FactConBase]
    public async Task Borrar_el_horario_deja_el_turno_en_conflicto_y_avisa()
    {
        var (c, _, odontologa, paciente) = await PrepararAsync();
        var idHorario = (await HabilitarAsync(c, odontologa, Martes)).Single();
        var id = await DarTurnoAsync(c, paciente, odontologa, A(Martes, 9));

        Assert.Equal(HttpStatusCode.NoContent, (await c.DeleteAsync($"/api/agenda/disponibilidad/{idHorario}")).StatusCode);

        var turno = await c.GetFromJsonAsync<Turno>($"/api/turnos/{id}");
        Assert.True(turno!.TieneConflictoHorario);
        Assert.Equal(1, await api.EscalarSqlAsync<int>(
            $"SELECT COUNT(*) FROM Notificacion WHERE IdTurno = {id} AND Tipo = 'ConflictoHorario' AND RolDestino = 'Recepcionista'"));
    }

    [FactConBase]
    public async Task Cancelar_pide_motivo_y_libera_el_horario()
    {
        var (c, _, odontologa, paciente) = await PrepararAsync();
        await HabilitarAsync(c, odontologa, Martes);
        var id = await DarTurnoAsync(c, paciente, odontologa, A(Martes, 9));

        var sinMotivo = await c.PostAsJsonAsync($"/api/turnos/{id}/cancelar", new { motivo = " " });
        Assert.Equal(HttpStatusCode.BadRequest, sinMotivo.StatusCode);
        Assert.Equal("motivo", await CampoConErrorAsync(sinMotivo));

        Assert.Equal(HttpStatusCode.NoContent, (await c.PostAsJsonAsync($"/api/turnos/{id}/cancelar", new { motivo = "Avisó por teléfono" })).StatusCode);
        var turno = await c.GetFromJsonAsync<Turno>($"/api/turnos/{id}");
        Assert.Equal("Cancelado", turno!.EstadoTurno);
        Assert.Equal("Avisó por teléfono", turno.MotivoCancelacion);

        await DarTurnoAsync(c, paciente, odontologa, A(Martes, 9));
        Assert.Equal(HttpStatusCode.BadRequest, (await c.PostAsJsonAsync($"/api/turnos/{id}/cancelar", new { motivo = "otra vez" })).StatusCode);
    }

    [FactConBase]
    public async Task Llegada_y_atencion_el_dia_del_turno()
    {
        var (c, recepcionista, odontologa, paciente) = await PrepararAsync();
        await HabilitarAsync(c, odontologa, Hoy, "00:00", "23:59");
        var id = await DarTurnoAsync(c, paciente, odontologa, A(Hoy, 0, 10));

        // Sin llegada no se confirma la atención.
        Assert.Equal(HttpStatusCode.BadRequest, (await c.PostAsync($"/api/turnos/{id}/atencion", null)).StatusCode);

        Assert.Equal(HttpStatusCode.NoContent, (await c.PutAsJsonAsync($"/api/turnos/{id}/asistencia", new { estado = "Tardanza" })).StatusCode);
        Assert.Equal(HttpStatusCode.NoContent, (await c.PostAsync($"/api/turnos/{id}/atencion", null)).StatusCode);

        var turno = await c.GetFromJsonAsync<Turno>($"/api/turnos/{id}");
        Assert.Equal("Tardanza", turno!.EstadoAsistencia);
        Assert.NotNull(turno.HoraLlegada);
        Assert.True(turno.AtencionConfirmada);
        Assert.Equal(recepcionista.IdUsuario, await api.EscalarSqlAsync<int>($"SELECT IdUsuarioConfirmaConsulta FROM Turno WHERE IdTurno = {id}"));

        // Ya atendido: no se cancela ni se cambia la asistencia.
        Assert.Equal(HttpStatusCode.BadRequest, (await c.PostAsJsonAsync($"/api/turnos/{id}/cancelar", new { motivo = "x" })).StatusCode);
        Assert.Equal(HttpStatusCode.BadRequest, (await c.PutAsJsonAsync($"/api/turnos/{id}/asistencia", new { estado = "Ausente" })).StatusCode);
    }

    [FactConBase]
    public async Task La_llegada_no_se_registra_antes_del_dia()
    {
        var (c, _, odontologa, paciente) = await PrepararAsync();
        await HabilitarAsync(c, odontologa, Martes);
        var id = await DarTurnoAsync(c, paciente, odontologa, A(Martes, 9));
        Assert.Equal(HttpStatusCode.BadRequest, (await c.PutAsJsonAsync($"/api/turnos/{id}/asistencia", new { estado = "Presente" })).StatusCode);
        Assert.Equal(HttpStatusCode.BadRequest, (await c.PutAsJsonAsync($"/api/turnos/{id}/asistencia", new { estado = "Ausente" })).StatusCode);
    }

    [FactConBase]
    public async Task Deuda_vencida_impide_dar_turnos()
    {
        var (c, recepcionista, odontologa, paciente) = await PrepararAsync();
        await HabilitarAsync(c, odontologa, Martes);
        await api.EjecutarSqlAsync($"""
            EXEC sp_set_session_context 'IdUsuario', {recepcionista.IdUsuario};
            INSERT INTO Cargo (IdPaciente, IdUsuarioCreador, Descripcion, Importe, FechaCargo)
            VALUES ({paciente}, {recepcionista.IdUsuario}, 'Consulta', 15000, DATEADD(DAY, -10, SYSDATETIME()));
            """);

        var r = await PedirTurnoAsync(c, paciente, odontologa, A(Martes, 9));
        Assert.Equal(HttpStatusCode.Conflict, r.StatusCode);
        Assert.Equal("idPaciente", await CampoConErrorAsync(r));
    }

    [FactConBase]
    public async Task Turnos_solo_para_odontologas_y_no_en_dias_pasados()
    {
        var (c, recepcionista, odontologa, paciente) = await PrepararAsync();
        await HabilitarAsync(c, odontologa, Martes);

        var aRecepcionista = await PedirTurnoAsync(c, paciente, recepcionista.IdUsuario, A(Martes, 9));
        Assert.Equal(HttpStatusCode.BadRequest, aRecepcionista.StatusCode);

        var pasado = await PedirTurnoAsync(c, paciente, odontologa, A(Hoy.AddDays(-1), 9));
        Assert.Equal(HttpStatusCode.BadRequest, pasado.StatusCode);
        Assert.Equal("inicio", await CampoConErrorAsync(pasado));
    }
}
