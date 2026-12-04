using Microsoft.EntityFrameworkCore;
using SistemaOdonto.Dominio.Agenda;
using SistemaOdonto.Dominio.Cobros;
using SistemaOdonto.Dominio.Consultas;
using SistemaOdonto.Dominio.ObrasSociales;
using SistemaOdonto.Dominio.Pacientes;
using SistemaOdonto.Dominio.Usuarios;

namespace SistemaOdonto.Infraestructura.Datos;

/// <summary>Fila de vw_DeudaPaciente (solo lectura).</summary>
public sealed class VistaDeuda
{
    public int IdPaciente { get; init; }
    public string Apellido { get; init; } = "";
    public string Nombre { get; init; } = "";
    public string? Telefono { get; init; }
    public string? Email { get; init; }
    public decimal DeudaTotal { get; init; }
    public decimal SaldoAFavor { get; init; }
    public int DiasDeudaMasAntigua { get; init; }
    public DateTime? FechaUltimoContacto { get; init; }
}

/// <summary>Fila de vw_SaldoCargo: saldo de cada cargo activo (solo lectura).</summary>
public sealed class VistaSaldoCargo
{
    public int IdCargo { get; init; }
    public int IdPaciente { get; init; }
    public decimal Saldo { get; init; }
    public int DiasDesdeCargo { get; init; }
}

/// <summary>Fila de vw_TransferenciaSinFactura (solo lectura).</summary>
public sealed class VistaTransferenciaSinFactura
{
    public int IdPago { get; init; }
    public int IdPaciente { get; init; }
    public string Apellido { get; init; } = "";
    public string Nombre { get; init; } = "";
    public string? Email { get; init; }
    public DateTime FechaHoraPago { get; init; }
    public decimal Importe { get; init; }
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
    public DbSet<VistaSaldoCargo> SaldosCargo => Set<VistaSaldoCargo>();
    public DbSet<VistaTransferenciaSinFactura> TransferenciasSinFactura => Set<VistaTransferenciaSinFactura>();
    public DbSet<Cargo> Cargos => Set<Cargo>();
    public DbSet<Pago> Pagos => Set<Pago>();
    public DbSet<ContactoDeuda> ContactosDeuda => Set<ContactoDeuda>();
    public DbSet<Consulta> Consultas => Set<Consulta>();
    public DbSet<ObraSocial> ObrasSociales => Set<ObraSocial>();
    public DbSet<Prestacion> Prestaciones => Set<Prestacion>();
    public DbSet<ListaArancel> ListasArancel => Set<ListaArancel>();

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
            e.Property(u => u.BloqueadoHasta).HasColumnType("datetime2(0)");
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
                (nameof(Paciente.NumeroAfiliado), 50),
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
            e.Property(v => v.SaldoAFavor).HasPrecision(12, 2);
        });
        modelo.Entity<VistaSaldoCargo>(e =>
        {
            e.HasNoKey();
            e.ToView("vw_SaldoCargo");
            e.Property(v => v.Saldo).HasPrecision(12, 2);
        });
        modelo.Entity<VistaTransferenciaSinFactura>(e =>
        {
            e.HasNoKey();
            e.ToView("vw_TransferenciaSinFactura");
            e.Property(v => v.Importe).HasPrecision(12, 2);
        });

        modelo.Entity<Cargo>(e =>
        {
            e.ToTable("Cargo", t =>
            {
                t.HasTrigger("TR_Cargo_Auditar");
                t.HasTrigger("TR_Cargo_ProtegerPagosAplicados");
            });
            e.HasKey(c => c.IdCargo);
            e.Property(c => c.Descripcion).HasMaxLength(250);
            e.Property(c => c.Importe).HasPrecision(12, 2);
            e.Property(c => c.Estado).HasMaxLength(20).IsUnicode(false);
            e.Property(c => c.MotivoAnulacion).HasMaxLength(500);
            e.Ignore(c => c.Activo);
        });

        modelo.Entity<Pago>(e =>
        {
            e.ToTable("Pago", t =>
            {
                t.HasTrigger("TR_Pago_Auditar");
                t.HasTrigger("TR_Pago_ProtegerAplicaciones");
            });
            e.HasKey(p => p.IdPago);
            e.Property(p => p.Importe).HasPrecision(12, 2);
            e.Property(p => p.MetodoPago).HasMaxLength(20).IsUnicode(false);
            e.Property(p => p.Observaciones).HasMaxLength(500);
            e.Property(p => p.NumeroFactura).HasMaxLength(20).IsUnicode(false);
            e.Property(p => p.Estado).HasMaxLength(20).IsUnicode(false);
            e.Property(p => p.MotivoAnulacion).HasMaxLength(500);
            e.Ignore(p => p.Activo);
            e.Ignore(p => p.Aplicado);
            e.Ignore(p => p.SinAplicar);
            e.HasMany(p => p.Aplicaciones).WithOne().HasForeignKey(a => a.IdPago);
            e.Navigation(p => p.Aplicaciones).UsePropertyAccessMode(PropertyAccessMode.Field);
        });

        modelo.Entity<PagoCargo>(e =>
        {
            e.ToTable("PagoCargo", t =>
            {
                t.HasTrigger("TR_PagoCargo_Auditar");
                t.HasTrigger("TR_PagoCargo_ValidarAplicacion");
            });
            e.HasKey(a => a.IdPagoCargo);
            e.Property(a => a.ImporteAplicado).HasPrecision(12, 2);
            e.HasOne(a => a.Cargo).WithMany().HasForeignKey(a => a.IdCargo);
        });

        modelo.Entity<ContactoDeuda>(e =>
        {
            e.ToTable("ContactoDeuda");
            e.HasKey(c => c.IdContacto);
            e.Property(c => c.MedioContacto).HasMaxLength(20).IsUnicode(false);
            e.Property(c => c.Resultado).HasMaxLength(150);
            e.Property(c => c.Observaciones).HasMaxLength(500);
        });
        modelo.Entity<VistaAlertaDeuda>(e =>
        {
            e.HasNoKey();
            e.ToView("vw_AlertaDeuda");
            e.Property(v => v.DeudaVencida).HasPrecision(12, 2);
        });

        modelo.Entity<Consulta>(e =>
        {
            e.ToTable("Consulta", t =>
            {
                t.HasTrigger("TR_Consulta_Validar");
                t.HasTrigger("TR_Consulta_ProtegerHistoria");
            });
            e.HasKey(c => c.IdConsulta);
            e.Property(c => c.Motivo).HasMaxLength(500);
            e.Property(c => c.ObservacionesProximoControl).HasMaxLength(500);
            e.Property(c => c.MotivoSinCargo).HasMaxLength(200);
            e.HasMany(c => c.Trabajos).WithOne().HasForeignKey(t => t.IdConsulta);
            e.Navigation(c => c.Trabajos).UsePropertyAccessMode(PropertyAccessMode.Field);
            e.HasMany(c => c.Aclaraciones).WithOne().HasForeignKey(a => a.IdConsulta);
            e.Navigation(c => c.Aclaraciones).UsePropertyAccessMode(PropertyAccessMode.Field);
        });

        modelo.Entity<Procedimiento>(e =>
        {
            e.ToTable("Procedimiento", t => t.HasTrigger("TR_Procedimiento_ProtegerHistoria"));
            e.HasKey(p => p.IdProcedimiento);
            e.Property(p => p.Descripcion).HasMaxLength(300);
        });

        modelo.Entity<ConsultaAclaracion>(e =>
        {
            e.ToTable("ConsultaAclaracion");
            e.HasKey(a => a.IdAclaracion);
            e.Property(a => a.Texto).HasMaxLength(1000);
        });

        modelo.Entity<ObraSocial>(e =>
        {
            e.ToTable("ObraSocial");
            e.HasKey(o => o.IdObraSocial);
            e.Property(o => o.Nombre).HasMaxLength(100);
            e.HasMany(o => o.Planes).WithOne().HasForeignKey(p => p.IdObraSocial);
            e.Navigation(o => o.Planes).UsePropertyAccessMode(PropertyAccessMode.Field);
        });

        modelo.Entity<PlanObraSocial>(e =>
        {
            e.ToTable("PlanObraSocial");
            e.HasKey(p => p.IdPlan);
            e.Property(p => p.Nombre).HasMaxLength(100);
        });

        modelo.Entity<Prestacion>(e =>
        {
            e.ToTable("Prestacion");
            e.HasKey(p => p.IdPrestacion);
            e.Property(p => p.Codigo).HasMaxLength(20).IsUnicode(false);
            e.Property(p => p.Descripcion).HasMaxLength(200);
        });

        modelo.Entity<ListaArancel>(e =>
        {
            e.ToTable("ListaArancel");
            e.HasKey(l => l.IdLista);
            e.Property(l => l.Nombre).HasMaxLength(100);
            // La base además exige que cada arancel sea de la misma obra social que su lista (FK compuesta).
            e.HasMany(l => l.Aranceles).WithOne().HasForeignKey(a => a.IdLista);
            e.Navigation(l => l.Aranceles).UsePropertyAccessMode(PropertyAccessMode.Field);
        });

        modelo.Entity<Arancel>(e =>
        {
            e.ToTable("Arancel");
            e.HasKey(a => new { a.IdLista, a.IdPrestacion, a.IdPlan });
            e.Property(a => a.Importe).HasPrecision(12, 2);
        });
    }
}
