using SistemaOdonto.Dominio.Usuarios;

namespace SistemaOdonto.Aplicacion.Autenticacion;

public interface IRepositorioUsuarios
{
    Task<Usuario?> BuscarPorEmailAsync(string email, CancellationToken ct);
    Task<Usuario?> BuscarPorIdAsync(int idUsuario, CancellationToken ct);
    void Agregar(Usuario usuario);
    Task GuardarAsync(CancellationToken ct);
}

public enum VerificacionContrasena { Incorrecta, Correcta, CorrectaRehashear }

public interface IHasheadorContrasenas
{
    string Hashear(string contrasena);
    VerificacionContrasena Verificar(string hash, string contrasena);
}

/// <summary>Cifra la clave TOTP antes de guardarla en la base.</summary>
public interface IProtectorSecretos
{
    string Proteger(byte[] secreto);
    byte[] Desproteger(string secretoProtegido);
}
