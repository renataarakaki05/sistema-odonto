using Microsoft.EntityFrameworkCore;
using SistemaOdonto.Dominio.Agenda;
using SistemaOdonto.Dominio.Pacientes;
using SistemaOdonto.Dominio.Usuarios;

namespace SistemaOdonto.Infraestructura.Datos;

/// <summary>Fila de vw_DeudaPaciente (solo lectura).</summary>
public sealed class VistaDeuda
{
    public int IdPaciente { get; init; }
    public decimal DeudaTotal { get; init; }
}

/// <summary>Fila de vw_AlertaDeuda: pacientes con deuda de más de 3 días (solo lectura).</summary>
public sealed class VistaAlertaDeuda
{
    public int IdPaciente { get; init; }
    public decimal DeudaVencida { get; init; }
}

/// <summary>
/// Acceso a la base con EF Core. El esquema lo manejan los scripts de base-de-datos/ (migrador
/// DbUp), no EF: acá solo se mapean las tablas existentes.
/// </summary>
public sealed class ContextoOdonto(DbContextOptions<ContextoOdonto> opciones) : DbContext(opciones)
{
    public DbSet<Usuario> Usuarios => Set<Usuario>();
    public DbSet<Paciente> Pacientes => Set<Paciente>();
    public DbSet<Turno> Turnos => Set<Turno>();
    public DbSet<Disponibilidad> Disponibilidades => Set<Disponibilidad>();
    public DbSet<VistaDeuda> Deudas => Set<VistaDeuda>();
    public DbSet<VistaAlertaDeuda> AlertasDeuda => Set<VistaAlertaDeuda>();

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

        modelo.Entity<Paciente>(e =>
        {
            e.ToTable("Paciente");
            e.HasKey(p => p.IdPaciente);
            e.Property(p => p.Dni).HasColumnName("DNI").HasMaxLength(20).IsUnicode(false);
            foreach (var (propiedad, largo) in new[]
            {
                (nameof(Paciente.Nombre), 100), (nameof(Paciente.Apellido), 100), (nameof(Paciente.Direccion), 200),
                (nameof(Paciente.Localidad), 100), (nameof(Paciente.CodigoPostal), 15), (nameof(Paciente.Email), 150),
                (nameof(Paciente.Telefono), 30), (nameof(Paciente.TelefonoLaboral), 30), (nameof(Paciente.Empresa), 100),
                (nameof(Paciente.ObraSocial), 100), (nameof(Paciente.NumeroAfiliado), 50), (nameof(Paciente.PlanCobertura), 100),
            })
            {
                e.Property(propiedad).HasMaxLength(largo).IsUnicode(false);
            }
            e.HasMany(p => p.Antecedentes).WithOne().HasForeignKey(a => a.IdPaciente);
            e.Navigation(p => p.Antecedentes).UsePropertyAccessMode(PropertyAccessMode.Field);
        });

        modelo.Entity<AntecedentePaciente>(e =>
        {
            e.ToTable("AntecedentePaciente");
            e.HasKey(a => a.IdAntecedente);
            e.Property(a => a.Tipo).HasMaxLength(20).IsUnicode(false);
            e.Property(a => a.Descripcion).HasMaxLength(500);
            e.Ignore(a => a.Vigente);
        });

        modelo.Entity<Turno>(e =>
        {
            e.ToTable("Turno", t =>
            {
                t.HasTrigger("TR_Turno_ValidarRoles");
                t.HasTrigger("TR_Turno_EvitarSuperposicion");
                t.HasTrigger("TR_Turno_ValidarDisponibilidad");
                t.HasTrigger("TR_Turno_ValidarDeuda");
                t.HasTrigger("TR_Turno_RegistrarHistorial");
                t.HasTrigger("TR_Turno_NotificarConflicto");
            });
            e.HasKey(t => t.IdTurno);
            e.Property(t => t.EstadoTurno).HasMaxLength(20).IsUnicode(false);
            e.Property(t => t.EstadoAsistencia).HasMaxLength(20).IsUnicode(false);
            e.Property(t => t.Observaciones).HasMaxLength(500);
            e.Property(t => t.MotivoCancelacion).HasMaxLength(500);
            e.Ignore(t => t.EstaReservado);
        });

        modelo.Entity<Disponibilidad>(e =>
        {
            e.ToTable("Disponibilidad", t =>
            {
                t.HasTrigger("TR_Disponibilidad_ValidarOdontologa");
                t.HasTrigger("TR_Disponibilidad_DetectarConflictos");
            });
            e.HasKey(d => d.IdDisponibilidad);
            e.Property(d => d.Estado).HasMaxLength(20).IsUnicode(false);
        });

        modelo.Entity<VistaDeuda>(e =>
        {
            e.HasNoKey();
            e.ToView("vw_DeudaPaciente");
            e.Property(v => v.DeudaTotal).HasPrecision(12, 2);
        });
        modelo.Entity<VistaAlertaDeuda>(e =>
        {
            e.HasNoKey();
            e.ToView("vw_AlertaDeuda");
            e.Property(v => v.DeudaVencida).HasPrecision(12, 2);
        });
    }
}
