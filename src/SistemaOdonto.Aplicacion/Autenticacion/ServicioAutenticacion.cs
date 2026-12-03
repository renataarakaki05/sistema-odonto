using SistemaOdonto.Dominio.Usuarios;

namespace SistemaOdonto.Aplicacion.Autenticacion;

public enum EstadoIngreso { CredencialesInvalidas, Bloqueado, RequiereConfigurarTotp, RequiereCodigo }

public sealed record ResultadoIngreso(EstadoIngreso Estado, Usuario? Usuario = null);

public enum EstadoCodigo { Incorrecto, Bloqueado, Correcto }

public sealed record ResultadoCodigo(EstadoCodigo Estado, Usuario? Usuario = null);

public sealed record ConfiguracionTotp(string SecretoBase32, string Uri);

/// <summary>
/// Ingreso en dos pasos: contraseña y código TOTP. Los errores de ambos pasos suman al mismo
/// contador de bloqueo, y el contador solo vuelve a cero con un ingreso completo; si no, quien
/// tuviera la contraseña podría probar códigos sin límite.
/// </summary>
public sealed class ServicioAutenticacion(
    IRepositorioUsuarios usuarios,
    IHasheadorContrasenas hasheador,
    IProtectorSecretos protector,
    TimeProvider reloj)
{
    public const string Emisor = "Consultorio odontológico";
    public const int LargoMinimoContrasena = 12;

    // Hash de una contraseña cualquiera: se verifica contra él cuando el email no existe, para
    // que la respuesta tarde lo mismo y no delate qué emails tienen cuenta.
    private readonly Lazy<string> _hashFicticio = new(() => hasheador.Hashear(Guid.NewGuid().ToString()));

    private DateTime AhoraUtc => reloj.GetUtcNow().UtcDateTime;

    public async Task<ResultadoIngreso> VerificarContrasenaAsync(string email, string contrasena, CancellationToken ct)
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
        {
            usuario.ActualizarHash(hasheador.Hashear(contrasena));
            await usuarios.GuardarAsync(ct);
        }

        return new(usuario.TieneTotpConfirmado ? EstadoIngreso.RequiereCodigo : EstadoIngreso.RequiereConfigurarTotp, usuario);
    }

    /// <summary>
    /// Clave para cargar en la app. Si ya se había generado una sin confirmar, se reutiliza
    /// (así recargar la página no invalida un QR ya escaneado). Null si la app ya está configurada.
    /// </summary>
    public async Task<ConfiguracionTotp?> ObtenerConfiguracionTotpAsync(int idUsuario, CancellationToken ct)
    {
        var usuario = await usuarios.BuscarPorIdAsync(idUsuario, ct);
        if (usuario is null || usuario.TieneTotpConfirmado) return null;

        byte[] secreto;
        if (usuario.SecretoTotp is null)
        {
            secreto = Totp.GenerarSecreto();
            usuario.IniciarConfiguracionTotp(protector.Proteger(secreto));
            await usuarios.GuardarAsync(ct);
        }
        else
        {
            secreto = protector.Desproteger(usuario.SecretoTotp);
        }

        return new(Totp.Base32(secreto), Totp.UriConfiguracion(Emisor, usuario.Email, secreto));
    }

    /// <summary>Segundo paso. Si la app no estaba confirmada, un código correcto la confirma.</summary>
    public async Task<ResultadoCodigo> VerificarCodigoAsync(int idUsuario, string codigo, CancellationToken ct)
    {
        var usuario = await usuarios.BuscarPorIdAsync(idUsuario, ct);
        if (usuario is null || !usuario.Activo || usuario.SecretoTotp is null)
            return new(EstadoCodigo.Incorrecto);
        if (usuario.EstaBloqueado(AhoraUtc))
            return new(EstadoCodigo.Bloqueado);

        var paso = Totp.Verificar(protector.Desproteger(usuario.SecretoTotp), codigo, reloj.GetUtcNow());
        var aceptado = paso is not null && (usuario.TieneTotpConfirmado ? usuario.UsarPasoTotp(paso.Value) : true);
        if (!aceptado)
        {
            usuario.RegistrarIntentoFallido(AhoraUtc);
            await usuarios.GuardarAsync(ct);
            return new(usuario.EstaBloqueado(AhoraUtc) ? EstadoCodigo.Bloqueado : EstadoCodigo.Incorrecto);
        }

        if (!usuario.TieneTotpConfirmado)
            usuario.ConfirmarTotp(AhoraUtc, paso!.Value);
        usuario.RegistrarIngresoExitoso();
        await usuarios.GuardarAsync(ct);
        return new(EstadoCodigo.Correcto, usuario);
    }

    /// <summary>Una sesión vale mientras la usuaria siga activa y no haya cambiado su contraseña o su app.</summary>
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
