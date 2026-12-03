using System.Net;
using System.Net.Http.Json;
using System.Text.Json;

namespace SistemaOdonto.Pruebas.Integracion;

/// <summary>Cobros contra la base real: saldos de las vistas, triggers de aplicación y auditoría.</summary>
[Collection(ColeccionApi.Nombre)]
public class CobrosPruebas(ApiConBase api)
{
    private record Creado(int Id);
    private record Cargo(int Id, DateTime Fecha, string Descripcion, decimal Importe, decimal Pagado, decimal Saldo, bool Vencido, string Estado, string? MotivoAnulacion);
    private record Aplicacion(int Id, int IdCargo, string Cargo, decimal Importe);
    private record Pago(int Id, decimal Importe, string MetodoPago, decimal SinAplicar, string Estado, string? NumeroFactura, List<Aplicacion> Aplicaciones, string RegistradoPor);
    private record Contacto(string Medio, string? Resultado);
    private record Cuenta(decimal Deuda, decimal DeudaVencida, decimal SaldoAFavor, List<Cargo> Cargos, List<Pago> Pagos, List<Contacto> Contactos);
    private record Deudor(int IdPaciente, decimal Deuda, decimal DeudaVencida, decimal SaldoAFavor, DateTime? UltimoContacto);
    private record SinFactura(int IdPago, int IdPaciente);

    private static readonly DateOnly Hoy = Aplicacion_.Hoy;

    private static class Aplicacion_
    {
        public static readonly DateOnly Hoy = SistemaOdonto.Aplicacion.HoraArgentina.Hoy(TimeProvider.System);
    }

    private async Task<(HttpClient Cliente, int IdPaciente)> PrepararAsync()
    {
        var (cliente, _) = await api.ClienteConSesionAsync();
        var r = await cliente.PostAsJsonAsync("/api/pacientes", new
        {
            nombre = "Cobro",
            apellido = "Prueba",
            dni = Random.Shared.NextInt64(10_000_000, 99_999_999).ToString(),
            email = "prueba@ejemplo.com",
        });
        r.EnsureSuccessStatusCode();
        return (cliente, (await r.Content.ReadFromJsonAsync<Creado>())!.Id);
    }

    private static async Task<int> CargoAsync(HttpClient c, int idPaciente, decimal importe, DateOnly? fecha = null, string descripcion = "Control")
    {
        var r = await c.PostAsJsonAsync($"/api/pacientes/{idPaciente}/cargos", new { descripcion, importe, fecha });
        Assert.Equal(HttpStatusCode.Created, r.StatusCode);
        return (await r.Content.ReadFromJsonAsync<Creado>())!.Id;
    }

    private static Task<HttpResponseMessage> PagarAsync(HttpClient c, int idPaciente, decimal importe, string metodoPago = "Efectivo",
        params (int IdCargo, decimal Importe)[] aplicaciones) =>
        c.PostAsJsonAsync($"/api/pacientes/{idPaciente}/pagos", new
        {
            importe,
            metodoPago,
            aplicaciones = aplicaciones.Select(a => new { idCargo = a.IdCargo, importe = a.Importe }),
        });

    private static async Task<int> PagoAsync(HttpClient c, int idPaciente, decimal importe, string metodoPago = "Efectivo",
        params (int, decimal)[] aplicaciones)
    {
        var r = await PagarAsync(c, idPaciente, importe, metodoPago, aplicaciones);
        Assert.Equal(HttpStatusCode.Created, r.StatusCode);
        return (await r.Content.ReadFromJsonAsync<Creado>())!.Id;
    }

    private static async Task<Cuenta> CuentaAsync(HttpClient c, int idPaciente) =>
        (await c.GetFromJsonAsync<Cuenta>($"/api/pacientes/{idPaciente}/cuenta"))!;

    private static async Task<string> CampoConErrorAsync(HttpResponseMessage r)
    {
        using var json = JsonDocument.Parse(await r.Content.ReadAsStringAsync());
        return json.RootElement.GetProperty("errors").EnumerateObject().Single().Name;
    }

    [FactConBase]
    public async Task Sin_sesion_no_se_ven_las_cuentas()
    {
        var cliente = api.CreateClient();
        Assert.Equal(HttpStatusCode.Unauthorized, (await cliente.GetAsync("/api/cobros/deudores")).StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized, (await cliente.GetAsync("/api/pacientes/1/cuenta")).StatusCode);
    }

    [FactConBase]
    public async Task Pago_parcial_repartido_a_mano_y_saldo_a_favor()
    {
        var (c, p) = await PrepararAsync();
        var viejo = await CargoAsync(c, p, 30000, Hoy.AddDays(-10), "Cuota 1");
        var nuevo = await CargoAsync(c, p, 20000, descripcion: "Cuota 2");

        // Paga 25.000: 5.000 a la cuota nueva, 15.000 a la vieja y 5.000 quedan a favor.
        await PagoAsync(c, p, 25000, "Efectivo", (nuevo, 5000), (viejo, 15000));

        var cuenta = await CuentaAsync(c, p);
        Assert.Equal(30000, cuenta.Deuda);
        Assert.Equal(15000, cuenta.DeudaVencida);
        Assert.Equal(5000, cuenta.SaldoAFavor);
        var cuota1 = cuenta.Cargos.Single(x => x.Id == viejo);
        Assert.Equal((15000m, 15000m, true), (cuota1.Pagado, cuota1.Saldo, cuota1.Vencido));
        Assert.False(cuenta.Cargos.Single(x => x.Id == nuevo).Vencido);
        Assert.Equal(2, cuenta.Pagos.Single().Aplicaciones.Count);

        var deudor = (await c.GetFromJsonAsync<List<Deudor>>("/api/cobros/deudores"))!.Single(d => d.IdPaciente == p);
        Assert.Equal((30000m, 15000m, 5000m), (deudor.Deuda, deudor.DeudaVencida, deudor.SaldoAFavor));
    }

    [FactConBase]
    public async Task Aplicar_despues_el_saldo_a_favor()
    {
        var (c, p) = await PrepararAsync();
        var pago = await PagoAsync(c, p, 10000);
        var cargo = await CargoAsync(c, p, 8000);

        var r = await c.PostAsJsonAsync($"/api/pacientes/{p}/pagos/{pago}/aplicaciones", new { aplicaciones = new[] { new { idCargo = cargo, importe = 8000 } } });
        Assert.Equal(HttpStatusCode.NoContent, r.StatusCode);

        var cuenta = await CuentaAsync(c, p);
        Assert.Equal((0m, 2000m), (cuenta.Deuda, cuenta.SaldoAFavor));
    }

    [FactConBase]
    public async Task No_se_aplica_mas_de_lo_que_se_debe_ni_a_cargos_de_otro()
    {
        var (c, p) = await PrepararAsync();
        var (_, otro) = await PrepararAsync();
        var cargo = await CargoAsync(c, p, 5000);
        var ajeno = await CargoAsync(c, otro, 5000);

        var demas = await PagarAsync(c, p, 10000, "Efectivo", (cargo, 6000));
        Assert.Equal(HttpStatusCode.BadRequest, demas.StatusCode);
        Assert.Equal("aplicaciones", await CampoConErrorAsync(demas));
        Assert.Equal(HttpStatusCode.BadRequest, (await PagarAsync(c, p, 10000, "Efectivo", (ajeno, 1000))).StatusCode);
        Assert.Equal(HttpStatusCode.BadRequest, (await PagarAsync(c, p, 1000, "Efectivo", (cargo, 2000))).StatusCode);

        // Nada de eso quedó guardado.
        Assert.Empty((await CuentaAsync(c, p)).Pagos);
    }

    [FactConBase]
    public async Task Anular_un_pago_aplicado_lo_desaplica_y_queda_auditado()
    {
        var (c, p) = await PrepararAsync();
        var cargo = await CargoAsync(c, p, 10000);
        var pago = await PagoAsync(c, p, 10000, "Efectivo", (cargo, 10000));
        Assert.Equal(0, (await CuentaAsync(c, p)).Deuda);

        var sinMotivo = await c.PostAsJsonAsync($"/api/pacientes/{p}/pagos/{pago}/anular", new { motivo = "" });
        Assert.Equal(HttpStatusCode.BadRequest, sinMotivo.StatusCode);

        Assert.Equal(HttpStatusCode.NoContent,
            (await c.PostAsJsonAsync($"/api/pacientes/{p}/pagos/{pago}/anular", new { motivo = "Se cargó dos veces" })).StatusCode);

        var cuenta = await CuentaAsync(c, p);
        Assert.Equal((10000m, 0m), (cuenta.Deuda, cuenta.SaldoAFavor));
        Assert.Equal("Anulado", cuenta.Pagos.Single().Estado);
        Assert.Empty(cuenta.Pagos.Single().Aplicaciones);
        Assert.Equal(1, await api.EscalarSqlAsync<int>(
            $"SELECT COUNT(*) FROM Auditoria WHERE Entidad = 'Pago' AND IdRegistro = {pago} AND JSON_VALUE(ValorNuevo, '$.Estado') = 'Anulado'"));
    }

    [FactConBase]
    public async Task Anular_un_cargo_pagado_deja_la_plata_a_favor()
    {
        var (c, p) = await PrepararAsync();
        var cargo = await CargoAsync(c, p, 7000);
        await PagoAsync(c, p, 7000, "Efectivo", (cargo, 7000));

        Assert.Equal(HttpStatusCode.NoContent,
            (await c.PostAsJsonAsync($"/api/pacientes/{p}/cargos/{cargo}/anular", new { motivo = "No correspondía" })).StatusCode);

        var cuenta = await CuentaAsync(c, p);
        Assert.Equal((0m, 7000m), (cuenta.Deuda, cuenta.SaldoAFavor));
        Assert.Equal(("Anulado", "No correspondía"), (cuenta.Cargos.Single().Estado, cuenta.Cargos.Single().MotivoAnulacion));
    }

    [FactConBase]
    public async Task Desaplicar_una_parte()
    {
        var (c, p) = await PrepararAsync();
        var cargo = await CargoAsync(c, p, 7000);
        var pago = await PagoAsync(c, p, 7000, "Efectivo", (cargo, 7000));
        var aplicacion = (await CuentaAsync(c, p)).Pagos.Single().Aplicaciones.Single().Id;

        Assert.Equal(HttpStatusCode.NoContent, (await c.DeleteAsync($"/api/pacientes/{p}/pagos/{pago}/aplicaciones/{aplicacion}")).StatusCode);
        var cuenta = await CuentaAsync(c, p);
        Assert.Equal((7000m, 7000m), (cuenta.Deuda, cuenta.SaldoAFavor));
    }

    [FactConBase]
    public async Task Transferencias_sin_factura_hasta_cargar_el_numero()
    {
        var (c, p) = await PrepararAsync();
        var pago = await PagoAsync(c, p, 5000, "Transferencia");
        Assert.Contains((await c.GetFromJsonAsync<List<SinFactura>>("/api/cobros/transferencias-sin-factura"))!, t => t.IdPago == pago);

        var r = await c.PutAsJsonAsync($"/api/pacientes/{p}/pagos/{pago}/factura", new { numero = "0001-00000123", fecha = Hoy });
        Assert.Equal(HttpStatusCode.NoContent, r.StatusCode);

        Assert.DoesNotContain((await c.GetFromJsonAsync<List<SinFactura>>("/api/cobros/transferencias-sin-factura"))!, t => t.IdPago == pago);
        Assert.Equal("0001-00000123", (await CuentaAsync(c, p)).Pagos.Single().NumeroFactura);
    }

    [FactConBase]
    public async Task Contacto_por_deuda_y_cargos_con_fecha_futura()
    {
        var (c, p) = await PrepararAsync();
        await CargoAsync(c, p, 5000, Hoy.AddDays(-5));
        Assert.Equal(HttpStatusCode.BadRequest,
            (await c.PostAsJsonAsync($"/api/pacientes/{p}/cargos", new { descripcion = "x", importe = 100, fecha = Hoy.AddDays(1) })).StatusCode);

        Assert.Equal(HttpStatusCode.NoContent,
            (await c.PostAsJsonAsync($"/api/pacientes/{p}/contactos", new { medio = "Telefono", resultado = "Paga el jueves" })).StatusCode);

        Assert.Equal("Paga el jueves", (await CuentaAsync(c, p)).Contactos.Single().Resultado);
        var deudor = (await c.GetFromJsonAsync<List<Deudor>>("/api/cobros/deudores"))!.Single(d => d.IdPaciente == p);
        Assert.NotNull(deudor.UltimoContacto);
    }

    [FactConBase]
    public async Task Paciente_inexistente_da_404()
    {
        var (c, _) = await PrepararAsync();
        Assert.Equal(HttpStatusCode.NotFound, (await c.GetAsync("/api/pacientes/999999/cuenta")).StatusCode);
        Assert.Equal(HttpStatusCode.NotFound, (await PagarAsync(c, 999999, 100)).StatusCode);
    }
}
