using SistemaOdonto.Dominio.Usuarios;

namespace SistemaOdonto.Aplicacion.Autenticacion;

public enum EstadoIngreso { CredencialesInvalidas, Bloqueado, Correcto }

public sealed record ResultadoIngreso(EstadoIngreso Estado, Usuario? Usuario = null);

/// <summary>
/// Ingreso con email y contraseña (decisión del cliente: sin código del teléfono). Como la contraseña es la
/// única barrera, los intentos fallidos bloquean la cuenta un rato y la API limita los pedidos por IP.
/// </summary>
public sealed class ServicioAutenticacion(IRepositorioUsuarios usuarios, IHasheadorContrasenas hasheador, TimeProvider reloj)
{
    public const int LargoMinimoContrasena = 12;

    // Hash de una contraseña cualquiera: se verifica contra él cuando el email no existe, para
    // que la respuesta tarde lo mismo y no delate qué emails tienen cuenta.
    private readonly Lazy<string> _hashFicticio = new(() => hasheador.Hashear(Guid.NewGuid().ToString()));

    private DateTime AhoraUtc => reloj.GetUtcNow().UtcDateTime;

    public async Task<ResultadoIngreso> IngresarAsync(string email, string contrasena, CancellationToken ct)
    {
        var usuario = await usuarios.BuscarPorEmailAsync(Usuario.NormalizarEmail(email), ct);
        if (usuario is null)
        {
            hasheador.Verificar(_hashFicticio.Value, contrasena);
            return new(EstadoIngreso.CredencialesInvalidas);
        }

        if (usuario.EstaBloqueado(AhoraUtc))
            return new(EstadoIngreso.Bloqueado);

        var verificacion = hasheador.Verificar(usuario.ContrasenaHash, contrasena);
        if (verificacion == VerificacionContrasena.Incorrecta)
        {
            usuario.RegistrarIntentoFallido(AhoraUtc);
            await usuarios.GuardarAsync(ct);
            return new(usuario.EstaBloqueado(AhoraUtc) ? EstadoIngreso.Bloqueado : EstadoIngreso.CredencialesInvalidas);
        }

        if (!usuario.Activo)
            return new(EstadoIngreso.CredencialesInvalidas);

        if (verificacion == VerificacionContrasena.CorrectaRehashear)
            usuario.ActualizarHash(hasheador.Hashear(contrasena));
        usuario.RegistrarIngresoExitoso();
        await usuarios.GuardarAsync(ct);
        return new(EstadoIngreso.Correcto, usuario);
    }

    /// <summary>Una sesión vale mientras la usuaria siga activa y no haya cambiado su contraseña.</summary>
    public async Task<bool> SesionVigenteAsync(int idUsuario, Guid selloSeguridad, CancellationToken ct)
    {
        var usuario = await usuarios.BuscarPorIdAsync(idUsuario, ct);
        return usuario is not null && usuario.Activo && usuario.SelloSeguridad == selloSeguridad;
    }

    public static string? ValidarContrasenaNueva(string contrasena) =>
        contrasena.Length < LargoMinimoContrasena
            ? $"La contraseña debe tener al menos {LargoMinimoContrasena} caracteres."
            : null;
}
