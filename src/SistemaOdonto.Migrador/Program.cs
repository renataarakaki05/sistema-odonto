using SistemaOdonto.Migrador;

// Uso:
//   dotnet run --project src/SistemaOdonto.Migrador -- --cadena "<cadena de conexión>" [--crear-base] [--marcar-existentes]
// Sin --cadena se usa la variable de entorno ConnectionStrings__SistemaOdontologico.

string? cadena = null;
bool crearBase = false, marcarExistentes = false;
for (var i = 0; i < args.Length; i++)
{
    switch (args[i])
    {
        case "--cadena" when i + 1 < args.Length: cadena = args[++i]; break;
        case "--crear-base": crearBase = true; break;
        case "--marcar-existentes": marcarExistentes = true; break;
        default:
            Console.Error.WriteLine($"Argumento desconocido: {args[i]}");
            return 2;
    }
}

cadena ??= Environment.GetEnvironmentVariable("ConnectionStrings__SistemaOdontologico");
if (string.IsNullOrWhiteSpace(cadena))
{
    Console.Error.WriteLine("Falta la cadena de conexión (--cadena o ConnectionStrings__SistemaOdontologico).");
    return 2;
}

return Migraciones.Ejecutar(cadena, crearBase, marcarExistentes, Console.WriteLine);
