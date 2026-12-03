using SistemaOdonto.Dominio;
using SistemaOdonto.Dominio.Consultas;

namespace SistemaOdonto.Pruebas.Consultas;

public class ConsultaPruebas
{
    private static readonly DateTime Ahora = new(2030, 1, 8, 9, 30, 0);

    private static DatosConsulta Datos(string? evolucion = "Bien", params string[] trabajos) =>
        new("Control", trabajos, evolucion, null, null);

    private static Consulta Nueva(DatosConsulta? datos = null) => Consulta.Crear(1, 2, null, datos ?? Datos(), 3, Ahora);

    [Fact]
    public void Exige_que_se_anote_algo()
    {
        var error = Assert.Throws<ErrorDeValidacion>(() => Nueva(Datos(evolucion: " ", "  ")));
        Assert.Contains("evolucion", error.Errores.Keys);
    }

    [Fact]
    public void Limpia_los_trabajos_vacios_y_sugiere_el_concepto()
    {
        var consulta = Nueva(Datos(null, " Cambio de arco ", "", "Ligaduras"));
        Assert.Equal(["Cambio de arco", "Ligaduras"], consulta.Trabajos.Select(t => t.Descripcion));
        Assert.Equal("Cambio de arco, Ligaduras", consulta.ConceptoParaCargo());
        Assert.Equal("Consulta", Nueva().ConceptoParaCargo());
    }

    [Fact]
    public void El_proximo_control_es_posterior_y_la_nota_lo_necesita()
    {
        Assert.Throws<ErrorDeValidacion>(() => Nueva(new("x", [], "Bien", DateOnly.FromDateTime(Ahora), null)));
        Assert.Throws<ErrorDeValidacion>(() => Nueva(new("x", [], "Bien", null, "Ajuste")));
        Assert.Equal(new DateOnly(2030, 2, 8), Nueva(new("x", [], "Bien", new DateOnly(2030, 2, 8), "Ajuste")).FechaProximoControl);
    }

    [Fact]
    public void Se_corrige_el_mismo_dia_y_no_al_siguiente()
    {
        var consulta = Nueva();
        consulta.Corregir(Datos("Mejor", "Ligaduras"), Ahora.AddHours(10));
        Assert.Equal("Mejor", consulta.EvolucionClinica);

        Assert.False(consulta.EsEditable(Ahora.AddDays(1)));
        Assert.Throws<ErrorDeValidacion>(() => consulta.Corregir(Datos("Otra"), Ahora.AddDays(1)));
        Assert.Equal("Mejor", consulta.EvolucionClinica);
    }

    [Fact]
    public void Aclaracion_con_texto()
    {
        var consulta = Nueva();
        Assert.Throws<ErrorDeValidacion>(() => consulta.Aclarar("  ", 3, Ahora.AddDays(2)));
        Assert.Equal("El arco era 0.018", consulta.Aclarar(" El arco era 0.018 ", 3, Ahora.AddDays(2)).Texto);
    }

    [Fact]
    public void No_se_cobra_con_motivo_y_sin_cargo_previo()
    {
        var consulta = Nueva();
        Assert.Throws<ErrorDeValidacion>(() => consulta.MarcarSinCargo("", tieneCargo: false));
        Assert.Throws<ErrorDeValidacion>(() => consulta.MarcarSinCargo("Cubre OSDE", tieneCargo: true));

        consulta.MarcarSinCargo(" Cubre OSDE ", tieneCargo: false);
        Assert.True(consulta.SinCargo);
        Assert.Equal("Cubre OSDE", consulta.MotivoSinCargo);

        consulta.DesmarcarSinCargo();
        Assert.False(consulta.SinCargo);
        Assert.Null(consulta.MotivoSinCargo);
    }
}
