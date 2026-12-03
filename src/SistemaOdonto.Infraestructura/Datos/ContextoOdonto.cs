using Microsoft.EntityFrameworkCore;
using SistemaOdonto.Dominio.Usuarios;

namespace SistemaOdonto.Infraestructura.Datos;

/// <summary>
/// Acceso a la base con EF Core. El esquema lo manejan los scripts de base-de-datos/ (migrador
/// DbUp), no EF: acá solo se mapean las tablas existentes.
/// </summary>
public sealed class ContextoOdonto(DbContextOptions<ContextoOdonto> opciones) : DbContext(opciones)
{
    public DbSet<Usuario> Usuarios => Set<Usuario>();

    protected override void OnModelCreating(ModelBuilder modelo)
    {
        modelo.Entity<Usuario>(e =>
        {
            // Las tablas con triggers no admiten el OUTPUT que EF usa por defecto: hay que declararlos.
            e.ToTable("Usuario", t => t.HasTrigger("TR_Usuario_ProtegerRolOdontologa"));
            e.HasKey(u => u.IdUsuario);
            e.Property(u => u.Nombre).HasMaxLength(100).IsUnicode(false);
            e.Property(u => u.Email).HasMaxLength(150).IsUnicode(false);
            e.Property(u => u.ContrasenaHash).HasMaxLength(255).IsUnicode(false);
            e.Property(u => u.Rol).HasMaxLength(30).IsUnicode(false);
            e.Property(u => u.SecretoTotp).HasMaxLength(500);
            e.Property(u => u.BloqueadoHasta).HasColumnType("datetime2(0)");
            e.Property(u => u.TotpConfirmadoEn).HasColumnType("datetime2(0)");
            e.Ignore(u => u.TieneTotpConfirmado);
        });
    }
}
