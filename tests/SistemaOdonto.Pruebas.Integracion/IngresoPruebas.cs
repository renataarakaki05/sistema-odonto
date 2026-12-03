using System.Net;
using System.Net.Http.Json;
using Microsoft.AspNetCore.Mvc.Testing;
using SistemaOdonto.Aplicacion.Autenticacion;

namespace SistemaOdonto.Pruebas.Integracion;

[Collection(ColeccionApi.Nombre)]
public class IngresoPruebas(ApiConBase api)
{
    private const string Clave = "clave-de-prueba-larga";

    private record RespuestaPaso(string Paso);
    private record Configuracion(string SecretoBase32, string Uri);
    private record Yo(int Id, string Nombre, string Rol);

    private HttpClient NuevoCliente() => api.CreateClient(new WebApplicationFactoryClientOptions { AllowAutoRedirect = false });

    private static byte[] DesdeBase32(string texto)
    {
        const string alfabeto = "ABCDEFGHIJKLMNOPQRSTUVWXYZ234567";
        var bytes = new List<byte>();
        int buffer = 0, bits = 0;
        foreach (var c in texto)
        {
            buffer = (buffer << 5) | alfabeto.IndexOf(c);
            bits += 5;
            if (bits >= 8) { bytes.Add((byte)(buffer >> (bits - 8))); bits -= 8; }
        }
        return [.. bytes];
    }

    /// <summary>Ingreso completo de una usuaria nueva: contraseña, configuración de la app y código.</summary>
    private async Task<(HttpClient Cliente, byte[] Secreto, HttpResponseMessage RespuestaCodigo)> IngresarPrimeraVezAsync(string email)
    {
        var cliente = NuevoCliente();
        var ingreso = await cliente.PostAsJsonAsync("/api/auth/ingresar", new { email, contrasena = Clave });
        Assert.Equal(HttpStatusCode.OK, ingreso.StatusCode);
        Assert.Equal("configurar-app", (await ingreso.Content.ReadFromJsonAsync<RespuestaPaso>())!.Paso);

        var config = await cliente.GetFromJsonAsync<Configuracion>("/api/auth/app-autenticacion");
        var secreto = DesdeBase32(config!.SecretoBase32);
        var codigo = Totp.Codigo(secreto, Totp.Paso(DateTimeOffset.UtcNow));
        var respuesta = await cliente.PostAsJsonAsync("/api/auth/codigo", new { codigo });
        return (cliente, secreto, respuesta);
    }

    [FactConBase]
    public async Task Flujo_completo_primera_vez_y_cierre_de_sesion()
    {
        var usuaria = await api.CrearUsuariaAsync(Clave);
        var (cliente, _, respuestaCodigo) = await IngresarPrimeraVezAsync(usuaria.Email);
        Assert.Equal(HttpStatusCode.OK, respuestaCodigo.StatusCode);

        var yo = await cliente.GetFromJsonAsync<Yo>("/api/auth/yo");
        Assert.Equal(usuaria.IdUsuario, yo!.Id);
        Assert.Equal("Recepcionista", yo.Rol);

        Assert.Equal(HttpStatusCode.NoContent, (await cliente.PostAsync("/api/auth/salir", null)).StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized, (await cliente.GetAsync("/api/auth/yo")).StatusCode);
    }

    [FactConBase]
    public async Task La_cookie_de_sesion_es_HttpOnly_y_SameSite_Strict()
    {
        var usuaria = await api.CrearUsuariaAsync(Clave);
        var (_, _, respuestaCodigo) = await IngresarPrimeraVezAsync(usuaria.Email);

        var cookie = respuestaCodigo.Headers.GetValues("Set-Cookie").Single(c => c.StartsWith("odonto.sesion="));
        Assert.Contains("httponly", cookie, StringComparison.OrdinalIgnoreCase);
        Assert.Contains("samesite=strict", cookie, StringComparison.OrdinalIgnoreCase);
    }

    [FactConBase]
    public async Task Sin_sesion_no_hay_acceso()
    {
        var cliente = NuevoCliente();
        Assert.Equal(HttpStatusCode.Unauthorized, (await cliente.GetAsync("/api/auth/yo")).StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized, (await cliente.GetAsync("/api/auth/app-autenticacion")).StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized, (await cliente.PostAsJsonAsync("/api/auth/codigo", new { codigo = "123456" })).StatusCode);
        Assert.Equal(HttpStatusCode.OK, (await cliente.GetAsync("/api/salud")).StatusCode);
    }

    [FactConBase]
    public async Task La_contrasena_sola_no_abre_sesion()
    {
        var usuaria = await api.CrearUsuariaAsync(Clave);
        var cliente = NuevoCliente();
        await cliente.PostAsJsonAsync("/api/auth/ingresar", new { email = usuaria.Email, contrasena = Clave });

        Assert.Equal(HttpStatusCode.Unauthorized, (await cliente.GetAsync("/api/auth/yo")).StatusCode);
    }

    [FactConBase]
    public async Task Contrasena_incorrecta_y_codigo_incorrecto()
    {
        var usuaria = await api.CrearUsuariaAsync(Clave);
        var cliente = NuevoCliente();
        Assert.Equal(HttpStatusCode.Unauthorized,
            (await cliente.PostAsJsonAsync("/api/auth/ingresar", new { email = usuaria.Email, contrasena = "otra-clave-larga" })).StatusCode);

        await cliente.PostAsJsonAsync("/api/auth/ingresar", new { email = usuaria.Email, contrasena = Clave });
        await cliente.GetAsync("/api/auth/app-autenticacion");
        Assert.Equal(HttpStatusCode.Unauthorized, (await cliente.PostAsJsonAsync("/api/auth/codigo", new { codigo = "000000" })).StatusCode);
    }

    [FactConBase]
    public async Task Cinco_errores_bloquean_la_cuenta()
    {
        var usuaria = await api.CrearUsuariaAsync(Clave);
        var cliente = NuevoCliente();
        for (var i = 0; i < 4; i++)
            await cliente.PostAsJsonAsync("/api/auth/ingresar", new { email = usuaria.Email, contrasena = "mal" });

        var quinta = await cliente.PostAsJsonAsync("/api/auth/ingresar", new { email = usuaria.Email, contrasena = "mal" });
        Assert.Equal(HttpStatusCode.Locked, quinta.StatusCode);
        var correcta = await cliente.PostAsJsonAsync("/api/auth/ingresar", new { email = usuaria.Email, contrasena = Clave });
        Assert.Equal(HttpStatusCode.Locked, correcta.StatusCode);
    }

    [FactConBase]
    public async Task Cambiar_la_contrasena_cierra_las_sesiones_abiertas()
    {
        var usuaria = await api.CrearUsuariaAsync(Clave);
        var (cliente, _, _) = await IngresarPrimeraVezAsync(usuaria.Email);
        Assert.Equal(HttpStatusCode.OK, (await cliente.GetAsync("/api/auth/yo")).StatusCode);

        await api.ConUsuariaAsync(usuaria.IdUsuario, async (u, repo) =>
        {
            u.CambiarContrasena(u.ContrasenaHash);
            await repo.GuardarAsync(default);
            return true;
        });

        Assert.Equal(HttpStatusCode.Unauthorized, (await cliente.GetAsync("/api/auth/yo")).StatusCode);
    }

    [FactConBase]
    public async Task La_clave_de_la_app_queda_cifrada_en_la_base()
    {
        var usuaria = await api.CrearUsuariaAsync(Clave);
        var (_, secreto, _) = await IngresarPrimeraVezAsync(usuaria.Email);

        var guardado = await api.ConUsuariaAsync(usuaria.IdUsuario, (u, _) => Task.FromResult(u.SecretoTotp!));
        Assert.DoesNotContain(Totp.Base32(secreto), guardado);
        Assert.DoesNotContain(Convert.ToBase64String(secreto), guardado);
    }
}
