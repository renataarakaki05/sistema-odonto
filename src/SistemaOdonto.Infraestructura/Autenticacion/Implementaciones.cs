using Microsoft.AspNetCore.DataProtection;
using Microsoft.AspNetCore.Identity;
using Microsoft.EntityFrameworkCore;
using SistemaOdonto.Aplicacion.Autenticacion;
using SistemaOdonto.Dominio.Usuarios;
using SistemaOdonto.Infraestructura.Datos;

namespace SistemaOdonto.Infraestructura.Autenticacion;

public sealed class RepositorioUsuarios(ContextoOdonto contexto) : IRepositorioUsuarios
{
    public Task<Usuario?> BuscarPorEmailAsync(string email, CancellationToken ct) =>
        contexto.Usuarios.SingleOrDefaultAsync(u => u.Email == email, ct);

    public Task<Usuario?> BuscarPorIdAsync(int idUsuario, CancellationToken ct) =>
        contexto.Usuarios.SingleOrDefaultAsync(u => u.IdUsuario == idUsuario, ct);

    public void Agregar(Usuario usuario) => contexto.Usuarios.Add(usuario);

    public Task GuardarAsync(CancellationToken ct) => contexto.SaveChangesAsync(ct);
}

/// <summary>PBKDF2 de ASP.NET Core Identity (con sal y muchas iteraciones; avisa cuando conviene rehashear).</summary>
public sealed class HasheadorContrasenas : IHasheadorContrasenas
{
    private static readonly PasswordHasher<object> Hasher = new();
    private static readonly object Nadie = new();

    public string Hashear(string contrasena) => Hasher.HashPassword(Nadie, contrasena);

    public VerificacionContrasena Verificar(string hash, string contrasena)
    {
        try
        {
            return Hasher.VerifyHashedPassword(Nadie, hash, contrasena) switch
            {
                PasswordVerificationResult.Success => VerificacionContrasena.Correcta,
                PasswordVerificationResult.SuccessRehashNeeded => VerificacionContrasena.CorrectaRehashear,
                _ => VerificacionContrasena.Incorrecta,
            };
        }
        catch (FormatException)
        {
            // Hash con otro formato (por ejemplo, el ficticio de los datos de prueba).
            return VerificacionContrasena.Incorrecta;
        }
    }
}

public sealed class ProtectorSecretos(IDataProtectionProvider proveedor) : IProtectorSecretos
{
    private readonly IDataProtector _protector = proveedor.CreateProtector("SistemaOdonto.Totp.v1");

    public string Proteger(byte[] secreto) => Convert.ToBase64String(_protector.Protect(secreto));

    public byte[] Desproteger(string secretoProtegido) => _protector.Unprotect(Convert.FromBase64String(secretoProtegido));
}
