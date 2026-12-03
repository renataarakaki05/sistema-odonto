var builder = WebApplication.CreateBuilder(args);

builder.Services.AddOpenApi();

var app = builder.Build();

if (app.Environment.IsDevelopment())
{
    app.MapOpenApi();
}

app.UseHttpsRedirection();

// Para el monitoreo de Azure App Service: responde si la API está levantada.
app.MapGet("/api/salud", () => Results.Ok(new { estado = "ok" }));

app.Run();
