using SistemaOdonto.Aplicacion.ObrasSociales;
using SistemaOdonto.Dominio;
using SistemaOdonto.Dominio.ObrasSociales;

namespace SistemaOdonto.Pruebas.ObrasSociales;

public class ObrasSocialesPruebas
{
    private static IReadOnlyList<IReadOnlyList<string?>> Hoja(params string?[][] filas) => filas;

    [Fact]
    public void Interpreta_una_planilla_como_la_de_Galeno()
    {
        // Datos inventados con la forma de la planilla real: títulos, dos tablas y cuentas de copago a la derecha.
        var tablas = PlanillaAranceles.Interpretar(Hoja(
            ["ARANCELES ORTODONCIA"],
            [],
            ["Cod.", "Detalle", "AZUL / BLANCO", "ORO / PLATA", null, "Copago", "100"],
            ["06.01", "Consulta de Ortodoncia", "1000.5", "1200", null, "x", "5"],
            ["", "Normas: la cuota final requiere fotos"],
            ["06.03.01", "Cuota 1", "2000.555", null],
            ["Cod.", "Detalle", "AZUL 200", "PLATA 250"],
            ["06.07.00", "Contención", "300", "350"]));

        Assert.Equal(2, tablas.Count);
        Assert.Equal(["AZUL", "BLANCO", "ORO", "PLATA"], tablas[0].Planes);
        Assert.Equal(["06.01", "06.03.01"], tablas[0].Filas.Select(f => f.Codigo));
        Assert.Equal(1000.5m, tablas[0].Filas[0].Importes["BLANCO"]);
        Assert.Equal(1200m, tablas[0].Filas[0].Importes["PLATA"]);
        // Sin valor en ORO/PLATA: esos planes no cubren la cuota.
        Assert.Equal(["AZUL", "BLANCO"], tablas[0].Filas[1].Importes.Keys.Order());
        Assert.Equal(2000.56m, tablas[0].Filas[1].Importes["AZUL"]);
        Assert.Equal(["AZUL 200", "PLATA 250"], tablas[1].Planes);
    }

    [Fact]
    public void Avisa_si_un_importe_no_es_un_numero_o_un_codigo_se_repite()
    {
        var error = Assert.Throws<ErrorDeValidacion>(() => PlanillaAranceles.Interpretar(Hoja(
            ["Cod.", "Detalle", "AZUL"],
            ["06.01", "Consulta", "mil"],
            ["06.02", "Estudio", "10"],
            ["06.02", "Estudio otra vez", "10"])));

        var mensaje = error.Errores["archivo"];
        Assert.Contains("\"mil\" no es un importe", mensaje);
        Assert.Contains("Códigos repetidos: 06.02", mensaje);
    }

    [Fact]
    public void Avisa_si_no_encuentra_ninguna_tabla()
    {
        var error = Assert.Throws<ErrorDeValidacion>(() => PlanillaAranceles.Interpretar(Hoja(["Hola"], ["06.01", "Consulta", "10"])));
        Assert.Contains("No se encontró ninguna tabla", error.Errores["archivo"]);
    }

    [Fact]
    public void Un_plan_no_se_repite_aunque_cambien_mayusculas_o_tildes()
    {
        var obra = ObraSocial.Crear(" Medifé ");
        Assert.Equal("Medifé", obra.Nombre);
        obra.AgregarPlan("Plata 460", 8, 18);

        Assert.Throws<ErrorDeValidacion>(() => obra.AgregarPlan("PLATA 460 ", null, null));
        Assert.Throws<ErrorDeValidacion>(() => obra.AgregarPlan("Oro", 18, 8));
    }

    [Theory]
    [InlineData(7, false)]
    [InlineData(8, true)]
    [InlineData(18, true)]
    [InlineData(19, false)]
    public void El_plan_cubre_segun_la_edad(int edad, bool cubre)
    {
        var plan = ObraSocial.Crear("Medifé").AgregarPlan("Bronce 270", 8, 18);
        Assert.Equal(cubre, plan.CubreEdad(edad));
    }

    [Fact]
    public void La_lista_fija_redondea_y_saca_importes()
    {
        var lista = ListaArancel.Crear(1, "Lista 1600", new DateOnly(2030, 1, 1), 1, new DateTime(2030, 1, 1));
        lista.FijarImporte(10, 20, 100.005m);
        lista.FijarImporte(10, 21, 50.005m);
        lista.FijarImporte(10, 20, 200);
        Assert.Equal([200m, 50.01m], lista.Aranceles.OrderBy(a => a.IdPlan).Select(a => a.Importe));

        lista.FijarImporte(10, 21, null);
        Assert.Single(lista.Aranceles);
        Assert.Throws<ErrorDeValidacion>(() => lista.FijarImporte(10, 20, -1));
    }

    [Theory]
    [InlineData("06.03.01", true)]
    [InlineData("A-12/3", true)]
    [InlineData("06 01", false)]
    [InlineData("", false)]
    public void Valida_el_codigo_de_la_practica(string codigo, bool valido)
    {
        if (valido) Prestacion.Crear(1, codigo, "Consulta");
        else Assert.Throws<ErrorDeValidacion>(() => Prestacion.Crear(1, codigo, "Consulta"));
    }
}
