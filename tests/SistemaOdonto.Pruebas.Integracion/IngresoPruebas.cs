using System.Net;
using System.Net.Http.Json;
using Microsoft.AspNetCore.Mvc.Testing;

namespace SistemaOdonto.Pruebas.Integracion;

[Collection(ColeccionApi.Nombre)]
public class IngresoPruebas(ApiConBase api)
{
    private const string Clave = "clave-de-prueba-larga";

    private record Yo(int Id, string Nombre, string Rol);

    private HttpClient NuevoCliente() => api.CreateClient(new WebApplicationFactoryClientOptions { AllowAutoRedirect = false });

    private static Task<HttpResponseMessage> IngresarAsync(HttpClient cliente, string email, string contrasena) =>
        cliente.PostAsJsonAsync("/api/auth/ingresar", new { email, contrasena });

    [FactConBase]
    public async Task Email_y_contrasena_abren_la_sesion_y_salir_la_cierra()
    {
        var usuaria = await api.CrearUsuariaAsync(Clave);
        var cliente = NuevoCliente();

        var ingreso = await IngresarAsync(cliente, usuaria.Email, Clave);
        Assert.Equal(HttpStatusCode.OK, ingreso.StatusCode);
        Assert.Equal(usuaria.IdUsuario, (await ingreso.Content.ReadFromJsonAsync<Yo>())!.Id);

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
        var ingreso = await IngresarAsync(NuevoCliente(), usuaria.Email, Clave);

        var cookie = ingreso.Headers.GetValues("Set-Cookie").Single(c => c.StartsWith("odonto.sesion="));
        Assert.Contains("httponly", cookie, StringComparison.OrdinalIgnoreCase);
        Assert.Contains("samesite=strict", cookie, StringComparison.OrdinalIgnoreCase);
    }

    [FactConBase]
    public async Task Sin_sesion_no_hay_acceso()
    {
        var cliente = NuevoCliente();
        Assert.Equal(HttpStatusCode.Unauthorized, (await cliente.GetAsync("/api/auth/yo")).StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized, (await cliente.GetAsync("/api/pacientes")).StatusCode);
        Assert.Equal(HttpStatusCode.OK, (await cliente.GetAsync("/api/salud")).StatusCode);
    }

    [FactConBase]
    public async Task Contrasena_incorrecta_no_abre_sesion()
    {
        var usuaria = await api.CrearUsuariaAsync(Clave);
        var cliente = NuevoCliente();

        Assert.Equal(HttpStatusCode.Unauthorized, (await IngresarAsync(cliente, usuaria.Email, "otra-clave-larga")).StatusCode);
        Assert.Equal(HttpStatusCode.Unauthorized, (await cliente.GetAsync("/api/auth/yo")).StatusCode);
    }

    [FactConBase]
    public async Task Cinco_errores_bloquean_la_cuenta()
    {
        var usuaria = await api.CrearUsuariaAsync(Clave);
        var cliente = NuevoCliente();
        for (var i = 0; i < 4; i++)
            await IngresarAsync(cliente, usuaria.Email, "mal");

        Assert.Equal(HttpStatusCode.Locked, (await IngresarAsync(cliente, usuaria.Email, "mal")).StatusCode);
        Assert.Equal(HttpStatusCode.Locked, (await IngresarAsync(cliente, usuaria.Email, Clave)).StatusCode);
    }

    [FactConBase]
    public async Task Cambiar_la_contrasena_cierra_las_sesiones_abiertas()
    {
        var (cliente, usuaria) = await api.ClienteConSesionAsync();
        Assert.Equal(HttpStatusCode.OK, (await cliente.GetAsync("/api/auth/yo")).StatusCode);

        await api.ConUsuariaAsync(usuaria.IdUsuario, async (u, repo) =>
        {
            u.CambiarContrasena(u.ContrasenaHash);
            await repo.GuardarAsync(default);
            return true;
        });

        Assert.Equal(HttpStatusCode.Unauthorized, (await cliente.GetAsync("/api/auth/yo")).StatusCode);
    }
}
