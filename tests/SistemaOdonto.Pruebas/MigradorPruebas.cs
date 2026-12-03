using SistemaOdonto.Migrador;

namespace SistemaOdonto.Pruebas;

public class MigradorPruebas
{
    [Fact]
    public void Quita_la_creacion_y_seleccion_de_base_y_deja_el_resto()
    {
        var script = "CREATE DATABASE SistemaOdontologico;\r\nGO\r\nUSE SistemaOdontologico;\r\nGO\r\nCREATE TABLE dbo.X (Id int);\r\n-- USE otra cosa\r\n";

        var resultado = new QuitarSeleccionDeBase().Process(script);

        Assert.DoesNotContain("CREATE DATABASE", resultado);
        Assert.DoesNotContain("USE SistemaOdontologico", resultado);
        Assert.Contains("CREATE TABLE dbo.X (Id int);", resultado);
        Assert.Contains("-- USE otra cosa", resultado);
    }

    [Fact]
    public void Embebe_el_esquema_completo()
    {
        Assert.Contains(Migraciones.ScriptEsquema, Migraciones.ScriptsEmbebidos());
    }

    [Fact]
    public void Las_migraciones_son_correlativas_desde_la_02()
    {
        var numeros = Migraciones.ScriptsEmbebidos()
            .Where(Migraciones.EsMigracion)
            .Select(Migraciones.NumeroDeMigracion)
            .ToList();

        Assert.NotEmpty(numeros);
        Assert.Equal(Enumerable.Range(2, numeros.Count), numeros);
    }

    [Fact]
    public void El_esquema_dice_hasta_que_migracion_incluye_y_no_es_posterior_a_la_ultima()
    {
        var ultima = Migraciones.ScriptsEmbebidos().Where(Migraciones.EsMigracion).Max(Migraciones.NumeroDeMigracion);

        var incluida = Migraciones.UltimaMigracionIncluidaEnEsquema();

        Assert.InRange(incluida, 2, ultima);
    }

    [Fact]
    public void Todo_script_embebido_es_el_esquema_o_una_migracion()
    {
        var otros = Migraciones.ScriptsEmbebidos()
            .Where(n => n != Migraciones.ScriptEsquema && !Migraciones.EsMigracion(n));

        Assert.Empty(otros);
    }
}
