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
        // Las opciones se arman por pedido, así cada contexto lleva la usuaria de ese pedido.
        servicios.AddDbContext<ContextoOdonto>((proveedor, o) => o
            .UseSqlServer(cadena)
            .AddInterceptors(new UsuarioEnLaSesionSql(proveedor.GetService<Aplicacion.IUsuarioActual>())));

        // Las claves de Data Protection cifran las cookies de sesión. Si se pierden, las sesiones
        // abiertas se cortan y hay que volver a ingresar. Localmente quedan en el perfil de Windows; en Azure se configura un directorio persistente
        // (o, más adelante, Blob Storage + Key Vault).
        var proteccion = servicios.AddDataProtection().SetApplicationName("SistemaOdonto");
        var directorioClaves = configuracion["DataProtection:DirectorioClaves"];
        if (!string.IsNullOrWhiteSpace(directorioClaves))
            proteccion.PersistKeysToFileSystem(new DirectoryInfo(directorioClaves));

        servicios.AddScoped<IRepositorioUsuarios, RepositorioUsuarios>();
        servicios.AddScoped<Aplicacion.Pacientes.IRepositorioPacientes, Pacientes.RepositorioPacientes>();
        servicios.AddScoped<Aplicacion.ObrasSociales.IRepositorioObrasSociales, ObrasSociales.RepositorioObrasSociales>();
        servicios.AddSingleton<Aplicacion.ObrasSociales.ILectorPlanilla, ObrasSociales.LectorPlanillaXlsx>();
        servicios.AddScoped<Aplicacion.Agenda.IRepositorioAgenda, Agenda.RepositorioAgenda>();
        servicios.AddScoped<Aplicacion.Cobros.IRepositorioCobros, Cobros.RepositorioCobros>();
        servicios.AddScoped<Aplicacion.Consultas.IRepositorioConsultas, Consultas.RepositorioConsultas>();
        servicios.AddSingleton<IHasheadorContrasenas, HasheadorContrasenas>();        return servicios;
    }
}
