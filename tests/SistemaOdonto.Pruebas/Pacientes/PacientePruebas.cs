using Microsoft.Extensions.Time.Testing;
using SistemaOdonto.Aplicacion;
using SistemaOdonto.Dominio;
using SistemaOdonto.Dominio.Pacientes;

namespace SistemaOdonto.Pruebas.Pacientes;

public class PacientePruebas
{
    private static readonly DateOnly Hoy = new(2030, 1, 7);

    private static DatosPaciente Datos(
        string nombre = "Martina", string apellido = "López", string dni = "30.123.456",
        DateOnly? nacimiento = null, string? email = null, string? obraSocial = "OSDE", string? afiliado = "123",
        string? plan = "210") =>
        new(nombre, apellido, dni, nacimiento, null, null, null, email, "11 5555-5555", null, null, obraSocial, afiliado, plan);

    private static ErrorDeValidacion ErrorAlCrear(DatosPaciente datos) =>
        Assert.Throws<ErrorDeValidacion>(() => Paciente.Crear(datos, Hoy));

    [Fact]
    public void Normaliza_DNI_y_recorta_espacios()
    {
        var p = Paciente.Crear(Datos(nombre: "  Martina ", dni: "30.123 456", email: " Martina@Ejemplo.com "), Hoy);

        Assert.Equal("30123456", p.Dni);
        Assert.Equal("Martina", p.Nombre);
        Assert.Equal("martina@ejemplo.com", p.Email);
    }

    [Fact]
    public void Junta_todos_los_errores_por_campo()
    {
        var error = ErrorAlCrear(Datos(nombre: " ", apellido: "", dni: "", email: "no-es-mail"));

        Assert.Equal(["apellido", "dni", "email", "nombre"], error.Errores.Keys.Order());
    }

    [Theory]
    [InlineData("2030-01-08", true)]
    [InlineData("2030-01-07", false)]
    [InlineData("1905-01-01", true)]
    public void Valida_la_fecha_de_nacimiento(string fecha, bool hayError)
    {
        var datos = Datos(nacimiento: DateOnly.Parse(fecha));
        if (hayError) Assert.Contains("fechaNacimiento", ErrorAlCrear(datos).Errores.Keys);
        else Paciente.Crear(datos, Hoy);
    }

    [Fact]
    public void Solo_acepta_las_obras_sociales_del_consultorio()
    {
        Assert.Contains("obraSocial", ErrorAlCrear(Datos(obraSocial: "IOMA")).Errores.Keys);
        Assert.Equal("Medifé", Paciente.Crear(Datos(obraSocial: "Medifé"), Hoy).ObraSocial);
    }

    [Fact]
    public void Un_particular_no_puede_tener_numero_de_afiliado()
    {
        Assert.Contains("numeroAfiliado", ErrorAlCrear(Datos(obraSocial: null, afiliado: "123")).Errores.Keys);

        var particular = Paciente.Crear(Datos(obraSocial: null, afiliado: null, plan: "basura"), Hoy);
        Assert.Null(particular.ObraSocial);
        Assert.Null(particular.PlanCobertura);
    }

    [Fact]
    public void Pasar_a_particular_borra_los_datos_de_cobertura()
    {
        var p = Paciente.Crear(Datos(), Hoy);
        p.Actualizar(Datos(obraSocial: null, afiliado: null), Hoy);

        Assert.Null(p.NumeroAfiliado);
        Assert.Null(p.PlanCobertura);
    }

    [Fact]
    public void Un_antecedente_se_da_de_baja_una_sola_vez_y_queda_registrado()
    {
        var p = Paciente.Crear(Datos(), Hoy);
        var alergia = p.AgregarAntecedente(TiposAntecedente.Alergia, " Penicilina ", esAlerta: true, idUsuario: 1, ahora: new DateTime(2030, 1, 7, 10, 0, 0));
        Assert.Equal("Penicilina", alergia.Descripcion);

        alergia.DarDeBaja(idUsuario: 2, ahora: new DateTime(2030, 1, 8, 9, 0, 0));
        Assert.False(alergia.Vigente);
        Assert.Equal(2, alergia.IdUsuarioBaja);
        Assert.Throws<ErrorDeValidacion>(() => alergia.DarDeBaja(1, new DateTime(2030, 1, 9)));
        Assert.Single(p.Antecedentes);
    }

    [Theory]
    [InlineData("Vacuna", "algo")]
    [InlineData("Alergia", "  ")]
    public void Valida_tipo_y_descripcion_del_antecedente(string tipo, string descripcion)
    {
        var p = Paciente.Crear(Datos(), Hoy);
        Assert.Throws<ErrorDeValidacion>(() => p.AgregarAntecedente(tipo, descripcion, false, 1, DateTime.Now));
    }

    [Fact]
    public void La_hora_argentina_es_UTC_menos_3()
    {
        var reloj = new FakeTimeProvider(new DateTimeOffset(2030, 1, 7, 2, 30, 0, TimeSpan.Zero));

        Assert.Equal(new DateTime(2030, 1, 6, 23, 30, 0), HoraArgentina.Ahora(reloj));
        Assert.Equal(new DateOnly(2030, 1, 6), HoraArgentina.Hoy(reloj));
    }
}
