using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Mvc.Testing;
using Microsoft.Data.SqlClient;
using Microsoft.Extensions.DependencyInjection;
using SistemaOdonto.Aplicacion.Autenticacion;
using SistemaOdonto.Dominio.Usuarios;
using SistemaOdonto.Migrador;

namespace SistemaOdonto.Pruebas.Integracion;

/// <summary>
/// La API completa contra una base real, creada con el migrador para esta corrida y borrada al final.
/// El servidor sale de la variable SISTEMAODONTO_PRUEBAS_SQL (cadena de conexión; la base se ignora).
/// Sin la variable, las pruebas se omiten.
/// </summary>
public sealed class ApiConBase : WebApplicationFactory<Program>, IAsyncLifetime
{
    public const string VariableServidor = "SISTEMAODONTO_PRUEBAS_SQL";

    private readonly string _cadena;
    private readonly string _cadenaMaster;
    private readonly string _base = $"SistemaOdonto_Prueba_{Guid.NewGuid():N}";

    public ApiConBase()
    {
        var servidor = Environment.GetEnvironmentVariable(VariableServidor) ?? "";
        _cadena = new SqlConnectionStringBuilder(servidor) { InitialCatalog = _base }.ConnectionString;
        _cadenaMaster = new SqlConnectionStringBuilder(servidor) { InitialCatalog = "master" }.ConnectionString;
    }

    protected override void ConfigureWebHost(IWebHostBuilder builder)
    {
        builder.UseEnvironment("Development");
        builder.UseSetting("ConnectionStrings:SistemaOdontologico", _cadena);
        builder.UseSetting("Autenticacion:SolicitudesPorMinuto", "10000");
    }

    // xUnit crea este objeto aunque todas las pruebas estén omitidas: sin servidor no se toca nada.
    private static bool HayServidor => !string.IsNullOrWhiteSpace(Environment.GetEnvironmentVariable(VariableServidor));

    public Task InitializeAsync()
    {
        if (!HayServidor) return Task.CompletedTask;
        var codigo = Migraciones.Ejecutar(_cadena, crearBase: true, marcarExistentes: false, log: _ => { });
        if (codigo != 0) throw new InvalidOperationException("El migrador no pudo crear la base de prueba.");
        return Task.CompletedTask;
    }

    async Task IAsyncLifetime.DisposeAsync()
    {
        await DisposeAsync();
        if (!HayServidor) return;
        SqlConnection.ClearAllPools();
        await using var cn = new SqlConnection(_cadenaMaster);
        await cn.OpenAsync();
        await using var cmd = cn.CreateCommand();
        cmd.CommandText = $"ALTER DATABASE [{_base}] SET SINGLE_USER WITH ROLLBACK IMMEDIATE; DROP DATABASE [{_base}];";
        await cmd.ExecuteNonQueryAsync();
    }

    public async Task<Usuario> CrearUsuariaAsync(string contrasena, string rol = Roles.Recepcionista)
    {
        using var alcance = Services.CreateScope();
        var usuarios = alcance.ServiceProvider.GetRequiredService<IRepositorioUsuarios>();
        var hasheador = alcance.ServiceProvider.GetRequiredService<IHasheadorContrasenas>();
        var usuaria = Usuario.Crear("Prueba", $"{Guid.NewGuid():N}@ejemplo.com", rol, hasheador.Hashear(contrasena));
        usuarios.Agregar(usuaria);
        await usuarios.GuardarAsync(default);
        return usuaria;
    }

    /// <summary>Cliente con una usuaria nueva que ya completó el ingreso (contraseña y código).</summary>
    public async Task<(HttpClient Cliente, Usuario Usuaria)> ClienteConSesionAsync(string rol = Roles.Recepcionista)
    {
        const string clave = "clave-de-prueba-larga";
        var usuaria = await CrearUsuariaAsync(clave, rol);
        var cliente = CreateClient(new Microsoft.AspNetCore.Mvc.Testing.WebApplicationFactoryClientOptions { AllowAutoRedirect = false });
        (await System.Net.Http.Json.HttpClientJsonExtensions.PostAsJsonAsync(cliente, "/api/auth/ingresar", new { email = usuaria.Email, contrasena = clave }))
            .EnsureSuccessStatusCode();
        await cliente.GetAsync("/api/auth/app-autenticacion");

        var secretoProtegido = await ConUsuariaAsync(usuaria.IdUsuario, (u, _) => Task.FromResult(u.SecretoTotp!));
        var secreto = Services.GetRequiredService<IProtectorSecretos>().Desproteger(secretoProtegido);
        var codigo = Totp.Codigo(secreto, Totp.Paso(DateTimeOffset.UtcNow));
        (await System.Net.Http.Json.HttpClientJsonExtensions.PostAsJsonAsync(cliente, "/api/auth/codigo", new { codigo }))
            .EnsureSuccessStatusCode();
        return (cliente, usuaria);
    }

    /// <summary>SQL directo sobre la base de prueba, para preparar datos de otros módulos (cargos, etc.).</summary>
    public async Task EjecutarSqlAsync(string sql)
    {
        await using var cn = new SqlConnection(_cadena);
        await cn.OpenAsync();
        await using var cmd = cn.CreateCommand();
        cmd.CommandText = sql;
        await cmd.ExecuteNonQueryAsync();
    }

    public async Task<T> EscalarSqlAsync<T>(string sql)
    {
        await using var cn = new SqlConnection(_cadena);
        await cn.OpenAsync();
        await using var cmd = cn.CreateCommand();
        cmd.CommandText = sql;
        return (T)(await cmd.ExecuteScalarAsync())!;
    }

    public async Task<T> ConUsuariaAsync<T>(int idUsuario, Func<Usuario, IRepositorioUsuarios, Task<T>> accion)
    {
        using var alcance = Services.CreateScope();
        var usuarios = alcance.ServiceProvider.GetRequiredService<IRepositorioUsuarios>();
        var usuaria = await usuarios.BuscarPorIdAsync(idUsuario, default) ?? throw new InvalidOperationException("No existe.");
        return await accion(usuaria, usuarios);
    }
}

/// <summary>Prueba que necesita SQL Server: se omite si no está configurada la variable.</summary>
public sealed class FactConBaseAttribute : FactAttribute
{
    public FactConBaseAttribute()
    {
        if (string.IsNullOrWhiteSpace(Environment.GetEnvironmentVariable(ApiConBase.VariableServidor)))
            Skip = $"Falta la variable {ApiConBase.VariableServidor} con la cadena de conexión al servidor de pruebas.";
    }
}

[CollectionDefinition(Nombre)]
public sealed class ColeccionApi : ICollectionFixture<ApiConBase>
{
    public const string Nombre = "API con base";
}
