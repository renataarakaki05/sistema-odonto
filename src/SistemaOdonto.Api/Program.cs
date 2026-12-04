using SistemaOdonto.Api.Agenda;
using SistemaOdonto.Api.Autenticacion;
using SistemaOdonto.Api.Cobros;
using SistemaOdonto.Api.Comun;
using SistemaOdonto.Api.Consultas;
using SistemaOdonto.Api.ObrasSociales;
using SistemaOdonto.Api.Pacientes;
using SistemaOdonto.Aplicacion;
using SistemaOdonto.Infraestructura;

var builder = WebApplication.CreateBuilder(args);

builder.Services.AddOpenApi();
builder.Services.AddProblemDetails();
builder.Services.AddExceptionHandler<ManejadorErrores>();
builder.Services.AddHttpContextAccessor();
builder.Services.AddScoped<IUsuarioActual, UsuarioActualHttp>();
builder.Services.AgregarAplicacion();
builder.Services.AgregarInfraestructura(builder.Configuration);
builder.Services.AgregarAutenticacion(builder.Environment);

var app = builder.Build();

// Comandos de consola (alta de usuarias, etc.) en lugar de levantar el servidor.
if (args.FirstOrDefault() == "usuario")
    return await ComandoUsuario.EjecutarAsync(args, app.Services);

if (app.Environment.IsDevelopment())
{
    app.MapOpenApi().AllowAnonymous();
}

app.UseExceptionHandler();
app.UseHttpsRedirection();
app.UseAuthentication();
app.UseAuthorization();
app.UseRateLimiter();

// Para el monitoreo de Azure App Service: responde si la API está levantada.
app.MapGet("/api/salud", () => Results.Ok(new { estado = "ok" })).AllowAnonymous();
app.MapearAutenticacion();
app.MapearPacientes();
app.MapearAgenda();
app.MapearCobros();
app.MapearConsultas();
app.MapearObrasSociales();

await app.RunAsync();
return 0;

public partial class Program;
