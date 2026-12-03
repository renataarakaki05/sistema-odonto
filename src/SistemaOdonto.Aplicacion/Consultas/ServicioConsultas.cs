using SistemaOdonto.Dominio;
using SistemaOdonto.Dominio.Agenda;
using SistemaOdonto.Dominio.Cobros;
using SistemaOdonto.Dominio.Consultas;

namespace SistemaOdonto.Aplicacion.Consultas;

public static class EstadosCobroConsulta
{
    public const string Pendiente = "Pendiente";
    public const string ConCargo = "ConCargo";
    public const string SinCargo = "SinCargo";
}

public sealed record AclaracionDto(DateTime Fecha, string Texto, string Autora);
public sealed record CargoDeConsultaDto(int Id, string Descripcion, decimal Importe);

public sealed record ConsultaDto(
    int Id, DateTime Fecha, int? IdTurno, string Odontologa, string? Motivo, IReadOnlyList<string> Trabajos,
    string? Evolucion, DateOnly? ProximoControl, string? NotaProximoControl, string RegistradaPor, DateTime FechaRegistro,
    bool Editable, IReadOnlyList<AclaracionDto> Aclaraciones,
    string EstadoCobro, string? MotivoSinCargo, IReadOnlyList<CargoDeConsultaDto> Cargos, string ConceptoSugerido);

/// <summary>Consulta atendida que recepción todavía no cobró ni marcó como "no se cobra".</summary>
public sealed record ConsultaSinCobrar(int IdConsulta, int IdPaciente, string Paciente, DateTime Fecha, string Concepto);

public sealed record SolicitudConsulta(
    int? IdTurno, int? IdOdontologa, string? Motivo, IReadOnlyList<string>? Trabajos, string? Evolucion,
    DateOnly? ProximoControl, string? NotaProximoControl);

public sealed record SolicitudCargoConsulta(string Descripcion, decimal Importe);

public interface IRepositorioConsultas
{
    Task<bool> ExistePacienteAsync(int idPaciente, CancellationToken ct);
    Task<bool> EsOdontologaAsync(int idUsuario, CancellationToken ct);
    Task<Turno?> TurnoAsync(int idTurno, CancellationToken ct);
    Task<Consulta?> ConsultaAsync(int idPaciente, int idConsulta, CancellationToken ct);
    Task<IReadOnlyList<Consulta>> HistoriaAsync(int idPaciente, CancellationToken ct);
    /// <summary>Cargos activos generados desde consultas del paciente.</summary>
    Task<IReadOnlyList<Cargo>> CargosDeConsultasAsync(int idPaciente, CancellationToken ct);
    Task<IReadOnlyDictionary<int, string>> NombresDeUsuariasAsync(IEnumerable<int> ids, CancellationToken ct);
    Task<IReadOnlyList<ConsultaSinCobrar>> SinCobrarAsync(CancellationToken ct);
    void Agregar(Consulta consulta);
    void Agregar(Cargo cargo);
    Task GuardarAsync(CancellationToken ct);
}

/// <summary>
/// Historia clínica: la odontóloga (o recepción, si se la dictan) anota cada atención. Registrar la
/// consulta de un turno confirma también la atención. El cargo lo genera recepción desde la consulta.
/// </summary>
public sealed class ServicioConsultas(IRepositorioConsultas consultas, IUsuarioActual usuaria, TimeProvider reloj)
{
    public async Task<IReadOnlyList<ConsultaDto>> HistoriaAsync(int idPaciente, CancellationToken ct)
    {
        await ExigirPaciente(idPaciente, ct);
        var historia = await consultas.HistoriaAsync(idPaciente, ct);
        var cargos = (await consultas.CargosDeConsultasAsync(idPaciente, ct)).ToLookup(c => c.IdConsulta);
        var nombres = await consultas.NombresDeUsuariasAsync(
            historia.SelectMany(c => c.Aclaraciones.Select(a => a.IdUsuario).Append(c.IdOdontologa).Append(c.IdUsuarioRegistro)).Distinct(), ct);
        string Quien(int id) => nombres.GetValueOrDefault(id, "?");
        var ahora = HoraArgentina.Ahora(reloj);

        return historia.Select(c =>
        {
            var deEsta = cargos[c.IdConsulta].Select(g => new CargoDeConsultaDto(g.IdCargo, g.Descripcion, g.Importe)).ToList();
            var estado = deEsta.Count > 0 ? EstadosCobroConsulta.ConCargo : c.SinCargo ? EstadosCobroConsulta.SinCargo : EstadosCobroConsulta.Pendiente;
            return new ConsultaDto(
                c.IdConsulta, c.FechaHoraConsulta, c.IdTurno, Quien(c.IdOdontologa), c.Motivo,
                c.Trabajos.OrderBy(t => t.IdProcedimiento).Select(t => t.Descripcion).ToList(),
                c.EvolucionClinica, c.FechaProximoControl, c.ObservacionesProximoControl,
                Quien(c.IdUsuarioRegistro), c.FechaHoraRegistro, c.EsEditable(ahora),
                c.Aclaraciones.OrderBy(a => a.FechaHora).Select(a => new AclaracionDto(a.FechaHora, a.Texto, Quien(a.IdUsuario))).ToList(),
                estado, c.MotivoSinCargo, deEsta, c.ConceptoParaCargo());
        }).ToList();
    }

    public Task<IReadOnlyList<ConsultaSinCobrar>> SinCobrarAsync(CancellationToken ct) => consultas.SinCobrarAsync(ct);

    public async Task<int> CrearAsync(int idPaciente, SolicitudConsulta s, CancellationToken ct)
    {
        await ExigirPaciente(idPaciente, ct);
        var ahora = HoraArgentina.Ahora(reloj);

        Turno? turno = null;
        int idOdontologa;
        if (s.IdTurno is { } idTurno)
        {
            turno = await consultas.TurnoAsync(idTurno, ct) ?? throw new ErrorDeValidacion("idTurno", "No existe ese turno.");
            idOdontologa = turno.IdOdontologa;
        }
        else
        {
            idOdontologa = s.IdOdontologa ?? (usuaria.IdUsuarioSiHay is { } yo && await consultas.EsOdontologaAsync(yo, ct) ? yo : 0);
            if (idOdontologa <= 0 || !await consultas.EsOdontologaAsync(idOdontologa, ct))
                throw new ErrorDeValidacion("idOdontologa", "Elegí la odontóloga que atendió.");
        }

        var consulta = Consulta.Crear(idPaciente, idOdontologa, turno, Datos(s), usuaria.IdUsuario, ahora);
        // Anotar la consulta del turno es confirmar que se lo atendió.
        if (turno is { ConsultaRealizada: not true }) turno.ConfirmarAtencion(usuaria.IdUsuario, ahora);

        consultas.Agregar(consulta);
        await consultas.GuardarAsync(ct);
        return consulta.IdConsulta;
    }

    public async Task CorregirAsync(int idPaciente, int idConsulta, SolicitudConsulta s, CancellationToken ct)
    {
        var consulta = await Buscar(idPaciente, idConsulta, ct);
        consulta.Corregir(Datos(s), HoraArgentina.Ahora(reloj));
        await consultas.GuardarAsync(ct);
    }

    public async Task AclararAsync(int idPaciente, int idConsulta, string texto, CancellationToken ct)
    {
        var consulta = await Buscar(idPaciente, idConsulta, ct);
        consulta.Aclarar(texto, usuaria.IdUsuario, HoraArgentina.Ahora(reloj));
        await consultas.GuardarAsync(ct);
    }

    /// <summary>
    /// Recepción genera el cargo de la consulta (ella decide el importe: depende de la cobertura).
    /// El cargo lleva la fecha de la consulta, que es desde cuando se debe.
    /// </summary>
    public async Task<int> GenerarCargoAsync(int idPaciente, int idConsulta, SolicitudCargoConsulta s, CancellationToken ct)
    {
        var consulta = await Buscar(idPaciente, idConsulta, ct);
        if (consulta.SinCargo)
            throw new ErrorDeValidacion("sinCargo", "La consulta está marcada como que no se cobra. Deshacé eso primero.");

        var ahora = HoraArgentina.Ahora(reloj);
        var fecha = consulta.FechaHoraConsulta < ahora ? consulta.FechaHoraConsulta : ahora;
        var cargo = Cargo.Crear(idPaciente, s.Descripcion, s.Importe, fecha, usuaria.IdUsuario, consulta.IdConsulta);
        consultas.Agregar(cargo);
        await consultas.GuardarAsync(ct);
        return cargo.IdCargo;
    }

    public async Task MarcarSinCargoAsync(int idPaciente, int idConsulta, string motivo, CancellationToken ct)
    {
        var consulta = await Buscar(idPaciente, idConsulta, ct);
        var tieneCargo = (await consultas.CargosDeConsultasAsync(idPaciente, ct)).Any(c => c.IdConsulta == idConsulta);
        consulta.MarcarSinCargo(motivo, tieneCargo);
        await consultas.GuardarAsync(ct);
    }

    public async Task DesmarcarSinCargoAsync(int idPaciente, int idConsulta, CancellationToken ct)
    {
        var consulta = await Buscar(idPaciente, idConsulta, ct);
        consulta.DesmarcarSinCargo();
        await consultas.GuardarAsync(ct);
    }

    private static DatosConsulta Datos(SolicitudConsulta s) =>
        new(s.Motivo, s.Trabajos ?? [], s.Evolucion, s.ProximoControl, s.NotaProximoControl);

    private async Task<Consulta> Buscar(int idPaciente, int idConsulta, CancellationToken ct) =>
        await consultas.ConsultaAsync(idPaciente, idConsulta, ct) ?? throw new NoEncontrado("No existe esa consulta para este paciente.");

    private async Task ExigirPaciente(int idPaciente, CancellationToken ct)
    {
        if (!await consultas.ExistePacienteAsync(idPaciente, ct)) throw new NoEncontrado("No existe ese paciente.");
    }
}
