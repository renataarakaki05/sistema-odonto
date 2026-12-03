using System.Text;
using SistemaOdonto.Aplicacion.Autenticacion;

namespace SistemaOdonto.Pruebas.Autenticacion;

public class TotpPruebas
{
    // Vectores de prueba del RFC 6238 (apéndice B), SHA-1, 8 dígitos.
    private static readonly byte[] SecretoRfc = Encoding.ASCII.GetBytes("12345678901234567890");

    [Theory]
    [InlineData(59, "94287082")]
    [InlineData(1111111109, "07081804")]
    [InlineData(1111111111, "14050471")]
    [InlineData(1234567890, "89005924")]
    [InlineData(2000000000, "69279037")]
    [InlineData(20000000000, "65353130")]
    public void Coincide_con_los_vectores_del_RFC_6238(long segundosUnix, string esperado)
    {
        var paso = Totp.Paso(DateTimeOffset.FromUnixTimeSeconds(segundosUnix));
        Assert.Equal(esperado, Totp.Codigo(SecretoRfc, paso, digitos: 8));
    }

    [Fact]
    public void Acepta_el_codigo_actual_y_los_vecinos_pero_no_mas_lejos()
    {
        var ahora = DateTimeOffset.FromUnixTimeSeconds(1_800_000_000);
        var paso = Totp.Paso(ahora);

        Assert.Equal(paso, Totp.Verificar(SecretoRfc, Totp.Codigo(SecretoRfc, paso), ahora));
        Assert.Equal(paso - 1, Totp.Verificar(SecretoRfc, Totp.Codigo(SecretoRfc, paso - 1), ahora));
        Assert.Equal(paso + 1, Totp.Verificar(SecretoRfc, Totp.Codigo(SecretoRfc, paso + 1), ahora));
        Assert.Null(Totp.Verificar(SecretoRfc, Totp.Codigo(SecretoRfc, paso - 2), ahora));
    }

    [Theory]
    [InlineData("")]
    [InlineData("12345")]
    [InlineData("1234567")]
    [InlineData("12a456")]
    public void Rechaza_codigos_mal_formados(string codigo)
    {
        Assert.Null(Totp.Verificar(SecretoRfc, codigo, DateTimeOffset.UtcNow));
    }

    [Fact]
    public void Base32_segun_RFC_4648()
    {
        Assert.Equal("MZXW6YTBOI", Totp.Base32(Encoding.ASCII.GetBytes("foobar")));
        Assert.Equal("MY", Totp.Base32(Encoding.ASCII.GetBytes("f")));
    }

    [Fact]
    public void La_uri_lleva_emisor_cuenta_y_secreto()
    {
        var uri = Totp.UriConfiguracion("Consultorio odontológico", "ana@ejemplo.com", Encoding.ASCII.GetBytes("foobar"));

        Assert.StartsWith("otpauth://totp/Consultorio%20odontol%C3%B3gico:ana%40ejemplo.com?", uri);
        Assert.Contains("secret=MZXW6YTBOI", uri);
        Assert.Contains("issuer=Consultorio%20odontol%C3%B3gico", uri);
    }
}
