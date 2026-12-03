namespace SistemaOdonto.Dominio.Usuarios;

public static class Roles
{
    public const string Odontologa = "Odontologa";
    public const string Recepcionista = "Recepcionista";

    public static bool EsValido(string rol) => rol is Odontologa or Recepcionista;
}

/// <summary>
/// Usuaria del sistema (tabla Usuario). Las fechas de bloqueo y de TOTP se guardan en UTC.
/// </summary>
public class Usuario
{
    public const int MaximoIntentosFallidos = 5;
    public static readonly TimeSpan DuracionBloqueo = TimeSpan.FromMinutes(15);

    public int IdUsuario { get; private set; }
    public string Nombre { get; private set; } = "";
    public string Email { get; private set; } = "";
    public string ContrasenaHash { get; private set; } = "";
    public string Rol { get; private set; } = "";
    public bool Activo { get; private set; } = true;
    public int IntentosFallidos { get; private set; }
    public DateTime? BloqueadoHasta { get; private set; }
    /// <summary>Clave TOTP cifrada por la aplicación.</summary>
    public string? SecretoTotp { get; private set; }
    public DateTime? TotpConfirmadoEn { get; private set; }
    public long? UltimoPasoTotp { get; private set; }
    public Guid SelloSeguridad { get; private set; } = Guid.NewGuid();

    private Usuario() { } // EF Core

    public static Usuario Crear(string nombre, string email, string rol, string contrasenaHash)
    {
        if (string.IsNullOrWhiteSpace(nombre)) throw new ArgumentException("Falta el nombre.", nameof(nombre));
        if (string.IsNullOrWhiteSpace(email)) throw new ArgumentException("Falta el email.", nameof(email));
        if (!Roles.EsValido(rol)) throw new ArgumentException($"Rol desconocido: {rol}.", nameof(rol));
        return new Usuario { Nombre = nombre.Trim(), Email = NormalizarEmail(email), Rol = rol, ContrasenaHash = contrasenaHash };
    }

    public static string NormalizarEmail(string email) => email.Trim().ToLowerInvariant();

    public bool TieneTotpConfirmado => TotpConfirmadoEn is not null;

    public bool EstaBloqueado(DateTime ahoraUtc) => BloqueadoHasta > ahoraUtc;

    /// <summary>Contraseña o código incorrecto. Al llegar al máximo, bloquea la cuenta y reinicia el contador.</summary>
    public void RegistrarIntentoFallido(DateTime ahoraUtc)
    {
        IntentosFallidos++;
        if (IntentosFallidos >= MaximoIntentosFallidos)
        {
            BloqueadoHasta = ahoraUtc + DuracionBloqueo;
            IntentosFallidos = 0;
        }
    }

    /// <summary>Ingreso completo (contraseña y código). Solo ahí se perdonan los errores anteriores.</summary>
    public void RegistrarIngresoExitoso()
    {
        IntentosFallidos = 0;
        BloqueadoHasta = null;
    }

    /// <summary>Cambia la contraseña y cierra las sesiones abiertas.</summary>
    public void CambiarContrasena(string contrasenaHash)
    {
        ContrasenaHash = contrasenaHash;
        SelloSeguridad = Guid.NewGuid();
    }

    /// <summary>El mismo hash con parámetros más fuertes: no cierra sesiones.</summary>
    public void ActualizarHash(string contrasenaHash) => ContrasenaHash = contrasenaHash;

    public void ActualizarDatos(string nombre, string rol)
    {
        if (!Roles.EsValido(rol)) throw new ArgumentException($"Rol desconocido: {rol}.", nameof(rol));
        Nombre = nombre.Trim();
        Rol = rol;
    }

    public void Activar() => Activo = true;

    public void IniciarConfiguracionTotp(string secretoProtegido)
    {
        if (TieneTotpConfirmado) throw new InvalidOperationException("La app de autenticación ya está configurada.");
        SecretoTotp = secretoProtegido;
    }

    public void ConfirmarTotp(DateTime ahoraUtc, long paso)
    {
        if (SecretoTotp is null) throw new InvalidOperationException("No se inició la configuración de la app.");
        TotpConfirmadoEn = ahoraUtc;
        UltimoPasoTotp = paso;
        SelloSeguridad = Guid.NewGuid();
    }

    /// <summary>Registra el intervalo del código aceptado. Devuelve false si ya se usó uno igual o posterior.</summary>
    public bool UsarPasoTotp(long paso)
    {
        if (UltimoPasoTotp >= paso) return false;
        UltimoPasoTotp = paso;
        return true;
    }

    /// <summary>Por pérdida del teléfono: al próximo ingreso tendrá que configurar la app de nuevo.</summary>
    public void RestablecerTotp()
    {
        SecretoTotp = null;
        TotpConfirmadoEn = null;
        UltimoPasoTotp = null;
        SelloSeguridad = Guid.NewGuid();
    }
}
