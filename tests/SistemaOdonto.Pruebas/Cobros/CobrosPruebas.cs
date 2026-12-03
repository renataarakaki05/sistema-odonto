using SistemaOdonto.Dominio;
using SistemaOdonto.Dominio.Cobros;

namespace SistemaOdonto.Pruebas.Cobros;

public class CobrosPruebas
{
    private static readonly DateTime Ahora = new(2030, 1, 8, 9, 0, 0);

    private static Cargo NuevoCargo(decimal importe = 30000, int idPaciente = 1) =>
        Cargo.Crear(idPaciente, "Control de ortodoncia", importe, Ahora, 2);

    private static Pago NuevoPago(decimal importe = 10000) => Pago.Crear(1, importe, MetodosPago.Efectivo, null, 2, Ahora);

    [Theory]
    [InlineData(0)]
    [InlineData(-5)]
    [InlineData(10.005)]
    public void Cargo_y_pago_rechazan_importes_invalidos(double importe)
    {
        Assert.Contains("importe", Assert.Throws<ErrorDeValidacion>(() => NuevoCargo((decimal)importe)).Errores.Keys);
        Assert.Contains("importe", Assert.Throws<ErrorDeValidacion>(() => NuevoPago((decimal)importe)).Errores.Keys);
    }

    [Fact]
    public void Pago_exige_metodo_conocido()
    {
        var error = Assert.Throws<ErrorDeValidacion>(() => Pago.Crear(1, 100, "Tarjeta", null, 2, Ahora));
        Assert.Contains("metodoPago", error.Errores.Keys);
    }

    [Fact]
    public void Aplicar_reparte_y_deja_el_resto_a_favor()
    {
        var pago = NuevoPago(10000);
        pago.Aplicar(NuevoCargo(), 6000, saldoCargo: 30000);
        Assert.Equal(6000, pago.Aplicado);
        Assert.Equal(4000, pago.SinAplicar);
    }

    [Fact]
    public void No_se_aplica_mas_que_el_pago_ni_que_el_saldo_del_cargo()
    {
        var pago = NuevoPago(10000);
        Assert.Throws<ErrorDeValidacion>(() => pago.Aplicar(NuevoCargo(), 12000, saldoCargo: 30000));
        Assert.Throws<ErrorDeValidacion>(() => pago.Aplicar(NuevoCargo(), 5000, saldoCargo: 3000));
        Assert.Throws<ErrorDeValidacion>(() => pago.Aplicar(NuevoCargo(idPaciente: 9), 1000, saldoCargo: 30000));
    }

    [Fact]
    public void No_se_aplica_a_un_cargo_anulado()
    {
        var cargo = NuevoCargo();
        cargo.Anular("Mal cargado");
        Assert.Throws<ErrorDeValidacion>(() => NuevoPago().Aplicar(cargo, 1000, 30000));
    }

    [Fact]
    public void Anular_exige_motivo_y_que_el_pago_no_este_aplicado()
    {
        var pago = NuevoPago();
        Assert.Contains("motivo", Assert.Throws<ErrorDeValidacion>(() => pago.Anular(" ")).Errores.Keys);

        pago.Aplicar(NuevoCargo(), 1000, 30000);
        Assert.Throws<ErrorDeValidacion>(() => pago.Anular("Cargado dos veces"));
    }

    [Fact]
    public void Un_pago_anulado_no_queda_a_favor_ni_se_aplica()
    {
        var pago = NuevoPago(10000);
        pago.Anular("Cargado dos veces");
        Assert.Equal(EstadosCobro.Anulado, pago.Estado);
        Assert.Equal(0, pago.SinAplicar);
        Assert.Throws<ErrorDeValidacion>(() => pago.Aplicar(NuevoCargo(), 1000, 30000));
        Assert.Throws<ErrorDeValidacion>(() => pago.Anular("otra vez"));
    }

    [Fact]
    public void Factura_con_numero_y_fecha_no_futura()
    {
        var pago = Pago.Crear(1, 100, MetodosPago.Transferencia, null, 2, Ahora);
        var hoy = DateOnly.FromDateTime(Ahora);
        Assert.Throws<ErrorDeValidacion>(() => pago.RegistrarFactura("", hoy, hoy));
        Assert.Throws<ErrorDeValidacion>(() => pago.RegistrarFactura("0001-00000012", hoy.AddDays(1), hoy));

        pago.RegistrarFactura(" 0001-00000012 ", hoy, hoy);
        Assert.Equal("0001-00000012", pago.NumeroFactura);
    }

    [Fact]
    public void Contacto_valida_el_medio()
    {
        Assert.Throws<ErrorDeValidacion>(() => ContactoDeuda.Crear(1, "WhatsApp", null, null, 2, Ahora));
        Assert.Equal("Telefono", ContactoDeuda.Crear(1, "Telefono", "Paga el jueves", null, 2, Ahora).MedioContacto);
    }
}
