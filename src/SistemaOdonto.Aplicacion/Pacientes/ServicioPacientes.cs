using SistemaOdonto.Dominio.Pacientes;

namespace SistemaOdonto.Aplicacion.Pacientes;

public sealed record PacienteResumen(
    int Id, string Apellido, string Nombre, string Dni, string? ObraSocial, string? Telefono,
    int CantidadAlertas, decimal Deuda, bool DeudaVencida);

public sealed record AntecedenteDto(
    int Id, string Tipo, string Descripcion, bool EsAlerta, DateTime FechaRegistro, string RegistradoPor);

public sealed record PacienteDetalle(
    int Id, DatosPaciente Datos, IReadOnlyList<AntecedenteDto> Antecedentes, decimal Deuda, bool DeudaVencida);

public sealed record SituacionDeuda(decimal Deuda, bool Vencida);

public interface IRepositorioPacientes
{
    /// <summary>Busca por apellido, nombre o DNI: cada palabra tiene que aparecer en alguno de los tres.</summary>
    Task<IReadOnlyList<PacienteResumen>> BuscarAsync(IReadOnlyList<string> palabras, int maximo, CancellationToken ct);
    Task<Paciente?> ObtenerAsync(int idPaciente, CancellationToken ct);
    Task<bool> ExisteDniAsync(string dni, int? exceptoIdPaciente, CancellationToken ct);
    Task<SituacionDeuda> DeudaAsync(int idPaciente, CancellationToken ct);
    Task<IReadOnlyDictionary<int, string>> NombresDeUsuariasAsync(IEnumerable<int> ids, CancellationToken ct);
    void Agregar(Paciente paciente);
    /// <summary>Guarda los cambios. Lanza <see cref="Conflicto"/> si el DNI ya existe (por ejemplo, alta simultánea).</summary>
    Task GuardarAsync(CancellationToken ct);
}

public sealed class ServicioPacientes(IRepositorioPacientes pacientes, IUsuarioActual usuaria, TimeProvider reloj)
{
    public const int MaximoResultados = 50;

    public Task<IReadOnlyList<PacienteResumen>> BuscarAsync(string? texto, CancellationToken ct)
    {
        var palabras = (texto ?? "")
            .Split(' ', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries)
            .Select(p => p.Replace(".", ""))
            .Where(p => p.Length > 0)
            .Take(5)
            .ToList();
        return pacientes.BuscarAsync(palabras, MaximoResultados, ct);
    }

    public async Task<PacienteDetalle> ObtenerAsync(int idPaciente, CancellationToken ct)
    {
        var paciente = await Buscar(idPaciente, ct);
        var vigentes = paciente.Antecedentes.Where(a => a.Vigente)
            .OrderByDescending(a => a.EsAlerta).ThenByDescending(a => a.FechaRegistro).ToList();
        var nombres = await pacientes.NombresDeUsuariasAsync(vigentes.Select(a => a.IdUsuario).Distinct(), ct);
        var deuda = await pacientes.DeudaAsync(idPaciente, ct);

        return new PacienteDetalle(
            paciente.IdPaciente,
            Datos(paciente),
            vigentes.Select(a => new AntecedenteDto(a.IdAntecedente, a.Tipo, a.Descripcion, a.EsAlerta, a.FechaRegistro,
                nombres.GetValueOrDefault(a.IdUsuario, "?"))).ToList(),
            deuda.Deuda,
            deuda.Vencida);
    }

    public async Task<int> CrearAsync(DatosPaciente datos, CancellationToken ct)
    {
        var paciente = Paciente.Crear(datos, HoraArgentina.Hoy(reloj));
        await VerificarDniLibre(paciente.Dni, null, ct);
        pacientes.Agregar(paciente);
        await pacientes.GuardarAsync(ct);
        return paciente.IdPaciente;
    }

    public async Task ActualizarAsync(int idPaciente, DatosPaciente datos, CancellationToken ct)
    {
        var paciente = await Buscar(idPaciente, ct);
        paciente.Actualizar(datos, HoraArgentina.Hoy(reloj));
        await VerificarDniLibre(paciente.Dni, idPaciente, ct);
        await pacientes.GuardarAsync(ct);
    }

    public async Task<int> AgregarAntecedenteAsync(int idPaciente, string tipo, string descripcion, bool esAlerta, CancellationToken ct)
    {
        var paciente = await Buscar(idPaciente, ct);
        var antecedente = paciente.AgregarAntecedente(tipo, descripcion, esAlerta, usuaria.IdUsuario, HoraArgentina.Ahora(reloj));
        await pacientes.GuardarAsync(ct);
        return antecedente.IdAntecedente;
    }

    public async Task DarDeBajaAntecedenteAsync(int idPaciente, int idAntecedente, CancellationToken ct)
    {
        var paciente = await Buscar(idPaciente, ct);
        var antecedente = paciente.Antecedentes.SingleOrDefault(a => a.IdAntecedente == idAntecedente)
            ?? throw new NoEncontrado("No existe ese antecedente para este paciente.");
        antecedente.DarDeBaja(usuaria.IdUsuario, HoraArgentina.Ahora(reloj));
        await pacientes.GuardarAsync(ct);
    }

    private async Task<Paciente> Buscar(int idPaciente, CancellationToken ct) =>
        await pacientes.ObtenerAsync(idPaciente, ct) ?? throw new NoEncontrado("No existe ese paciente.");

    private async Task VerificarDniLibre(string dni, int? exceptoId, CancellationToken ct)
    {
        if (await pacientes.ExisteDniAsync(dni, exceptoId, ct))
            throw new Conflicto("dni", "Ya hay un paciente con ese DNI.");
    }

    private static DatosPaciente Datos(Paciente p) => new(
        p.Nombre, p.Apellido, p.Dni, p.FechaNacimiento, p.Direccion, p.Localidad, p.CodigoPostal, p.Email,
        p.Telefono, p.TelefonoLaboral, p.Empresa, p.ObraSocial, p.NumeroAfiliado, p.PlanCobertura);
}
