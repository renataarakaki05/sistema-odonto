using Microsoft.AspNetCore.DataProtection;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection;
using SistemaOdonto.Aplicacion.Autenticacion;
using SistemaOdonto.Infraestructura.Autenticacion;
using SistemaOdonto.Infraestructura.Datos;

namespace SistemaOdonto.Infraestructura;

public static class DependencyInjection
{
    public static IServiceCollection AgregarInfraestructura(this IServiceCollection servicios, IConfiguration configuracion)
    {
        var cadena = configuracion.GetConnectionString("SistemaOdontologico")
            ?? throw new InvalidOperationException("Falta la cadena de conexión ConnectionStrings:SistemaOdontologico.");
        servicios.AddDbContext<ContextoOdonto>(o => o.UseSqlServer(cadena));

        // Las claves de Data Protection cifran las cookies de sesión y las claves TOTP guardadas.
        // Si se pierden, nadie puede entrar hasta restablecer la app de autenticación.
        // Localmente quedan en el perfil de Windows; en Azure se configura un directorio persistente
        // (o, más adelante, Blob Storage + Key Vault).
        var proteccion = servicios.AddDataProtection().SetApplicationName("SistemaOdonto");
        var directorioClaves = configuracion["DataProtection:DirectorioClaves"];
        if (!string.IsNullOrWhiteSpace(directorioClaves))
            proteccion.PersistKeysToFileSystem(new DirectoryInfo(directorioClaves));

        servicios.AddScoped<IRepositorioUsuarios, RepositorioUsuarios>();
        servicios.AddScoped<Aplicacion.Pacientes.IRepositorioPacientes, Pacientes.RepositorioPacientes>();
        servicios.AddSingleton<IHasheadorContrasenas, HasheadorContrasenas>();
        servicios.AddSingleton<IProtectorSecretos, ProtectorSecretos>();
        return servicios;
    }
}
