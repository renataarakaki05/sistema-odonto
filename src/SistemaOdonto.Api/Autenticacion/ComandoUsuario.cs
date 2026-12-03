using System.Text;
using SistemaOdonto.Aplicacion.Autenticacion;
using SistemaOdonto.Dominio.Usuarios;

namespace SistemaOdonto.Api.Autenticacion;

/// <summary>
/// Alta de usuarias y cambio de contraseña desde la consola, para la puesta en marcha (todavía
/// no hay pantalla de administración):
///   dotnet run --project src/SistemaOdonto.Api -- usuario --email ana@consultorio.com --nombre "Ana" --rol Odontologa
///   dotnet run --project src/SistemaOdonto.Api -- usuario --email ana@consultorio.com              (cambiar contraseña)
///   dotnet run --project src/SistemaOdonto.Api -- usuario --email ana@consultorio.com --desbloquear
/// La contraseña se pide por consola, sin mostrarla (se ve un * por letra).
/// </summary>
public static class ComandoUsuario
{
    public static async Task<int> EjecutarAsync(string[] args, IServiceProvider proveedor)
    {
        string? email = null, nombre = null, rol = null;
        var desbloquear = false;
        for (var i = 1; i < args.Length; i++)
        {
            switch (args[i])
            {
                case "--email" when i + 1 < args.Length: email = args[++i]; break;
                case "--nombre" when i + 1 < args.Length: nombre = args[++i]; break;
                case "--rol" when i + 1 < args.Length: rol = args[++i]; break;
                case "--desbloquear": desbloquear = true; break;
                default: Console.Error.WriteLine($"Argumento desconocido: {args[i]}"); return 2;
            }
        }
        if (email is null) { Console.Error.WriteLine("Falta --email."); return 2; }
        if (rol is not null && !Roles.EsValido(rol)) { Console.Error.WriteLine($"Rol inválido. Usar {Roles.Odontologa} o {Roles.Recepcionista}."); return 2; }

        using var alcance = proveedor.CreateScope();
        var usuarios = alcance.ServiceProvider.GetRequiredService<IRepositorioUsuarios>();
        var hasheador = alcance.ServiceProvider.GetRequiredService<IHasheadorContrasenas>();
        var usuario = await usuarios.BuscarPorEmailAsync(Usuario.NormalizarEmail(email), CancellationToken.None);

        if (desbloquear)
        {
            if (usuario is null) { Console.Error.WriteLine("No existe una usuaria con ese email."); return 1; }
            usuario.Desbloquear();
            await usuarios.GuardarAsync(CancellationToken.None);
            Console.WriteLine("Cuenta desbloqueada: ya puede volver a ingresar.");
            return 0;
        }

        if (usuario is null && (nombre is null || rol is null))
        {
            Console.Error.WriteLine("Para crear una usuaria nueva hacen falta --nombre y --rol.");
            return 2;
        }

        var contrasena = LeerContrasena("Contraseña nueva: ");
        if (ServicioAutenticacion.ValidarContrasenaNueva(contrasena) is { } error) { Console.Error.WriteLine(error); return 1; }
        if (LeerContrasena("Repetir contraseña: ") != contrasena) { Console.Error.WriteLine("Las contraseñas no coinciden."); return 1; }

        var hash = hasheador.Hashear(contrasena);
        if (usuario is null)
        {
            usuarios.Agregar(Usuario.Crear(nombre!, email, rol!, hash));
            Console.WriteLine("Usuaria creada. Ya puede ingresar con su email y contraseña.");
        }
        else
        {
            usuario.CambiarContrasena(hash);
            usuario.Desbloquear();
            if (nombre is not null || rol is not null)
                usuario.ActualizarDatos(nombre ?? usuario.Nombre, rol ?? usuario.Rol);
            usuario.Activar();
            Console.WriteLine("Contraseña actualizada. Las sesiones abiertas se cerraron.");
        }
        await usuarios.GuardarAsync(CancellationToken.None);
        return 0;
    }

    private static string LeerContrasena(string mensaje)
    {
        Console.Write(mensaje);
        // Entrada redirigida (scripts): PowerShell puede anteponer la marca BOM de UTF-8, que no es parte de la clave.
        if (Console.IsInputRedirected) return (Console.ReadLine() ?? "").TrimStart('﻿');

        var texto = new StringBuilder();
        while (true)
        {
            var tecla = Console.ReadKey(intercept: true);
            if (tecla.Key == ConsoleKey.Enter) break;
            // Un * por letra: no muestra la clave, pero deja ver cuántas se escribieron y si se borró.
            if (tecla.Key == ConsoleKey.Backspace)
            {
                if (texto.Length > 0) { texto.Length--; Console.Write("\b \b"); }
            }
            else if (!char.IsControl(tecla.KeyChar)) { texto.Append(tecla.KeyChar); Console.Write('*'); }
        }
        Console.WriteLine();
        return texto.ToString();
    }
}
