using Microsoft.Extensions.DependencyInjection;
using SistemaOdonto.Aplicacion.Autenticacion;

namespace SistemaOdonto.Aplicacion;

public static class DependencyInjection
{
    public static IServiceCollection AgregarAplicacion(this IServiceCollection servicios)
    {
        servicios.AddSingleton(TimeProvider.System);
        servicios.AddScoped<ServicioAutenticacion>();
        servicios.AddScoped<Pacientes.ServicioPacientes>();
        servicios.AddScoped<ObrasSociales.ServicioObrasSociales>();
        servicios.AddScoped<Agenda.ServicioAgenda>();
        servicios.AddScoped<Cobros.ServicioCobros>();
        servicios.AddScoped<Consultas.ServicioConsultas>();
        return servicios;
    }
}
