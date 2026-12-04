using SistemaOdonto.Dominio;
using SistemaOdonto.Dominio.ObrasSociales;

namespace SistemaOdonto.Aplicacion.ObrasSociales;

public sealed record PlanDto(int Id, string Nombre, int? EdadMinima, int? EdadMaxima, bool Activo);
public sealed record ObraSocialDto(int Id, string Nombre, bool Activa, IReadOnlyList<PlanDto> Planes);
public sealed record PrestacionDto(int Id, string Codigo, string Descripcion, bool Activa);
public sealed record ListaResumen(int Id, string Nombre, DateOnly VigenteDesde, string CargadaPor, DateTime FechaCarga, int CantidadValores);
public sealed record FilaArancel(int IdPrestacion, string Codigo, string Descripcion, IReadOnlyDictionary<int, decimal> Importes);
public sealed record ListaDetalle(int Id, string Nombre, DateOnly VigenteDesde, IReadOnlyList<FilaArancel> Filas);
public sealed record ResultadoImportacion(int IdLista, int Prestaciones, int PrestacionesNuevas, int Valores, IReadOnlyList<string> Planes);

public interface IRepositorioObrasSociales
{
    Task<IReadOnlyList<ObraSocial>> ListarAsync(CancellationToken ct);
    Task<ObraSocial?> ObtenerAsync(int idObraSocial, CancellationToken ct);
    Task<bool> ExisteNombreAsync(string nombre, int? exceptoId, CancellationToken ct);
    Task<IReadOnlyList<Prestacion>> PrestacionesAsync(int idObraSocial, CancellationToken ct);
    Task<IReadOnlyList<ListaResumen>> ListasAsync(int idObraSocial, CancellationToken ct);
    Task<ListaArancel?> ObtenerListaAsync(int idObraSocial, int idLista, CancellationToken ct);
    Task<bool> ExisteVigenciaAsync(int idObraSocial, DateOnly vigenteDesde, CancellationToken ct);
    void Agregar(ObraSocial obra);
    void Agregar(Prestacion prestacion);
    void Agregar(ListaArancel lista);
    void Quitar(ListaArancel lista);
    Task GuardarAsync(CancellationToken ct);
}

/// <summary>Lee la primera hoja de una planilla (.xlsx) como texto, celda por celda.</summary>
public interface ILectorPlanilla
{
    /// <summary>Filas de la hoja; cada fila, sus celdas por columna (null = vacía). Lanza ErrorDeValidacion si no es una planilla.</summary>
    IReadOnlyList<IReadOnlyList<string?>> Leer(Stream archivo);
}

/// <summary>
/// Obras sociales, planes, prácticas y listas de aranceles. Ambas usuarias pueden cargarlos
/// (el cliente pidió que las dos puedan hacer todo).
/// </summary>
public sealed class ServicioObrasSociales(
    IRepositorioObrasSociales repositorio, ILectorPlanilla lector, IUsuarioActual usuaria, TimeProvider reloj)
{
    public async Task<IReadOnlyList<ObraSocialDto>> ListarAsync(CancellationToken ct) =>
        (await repositorio.ListarAsync(ct)).Select(Dto).ToList();

    public async Task<int> CrearAsync(string nombre, CancellationToken ct)
    {
        var obra = ObraSocial.Crear(nombre);
        await VerificarNombreLibre(obra.Nombre, null, ct);
        repositorio.Agregar(obra);
        await repositorio.GuardarAsync(ct);
        return obra.IdObraSocial;
    }

    public async Task ActualizarAsync(int id, string nombre, bool activa, CancellationToken ct)
    {
        var obra = await Buscar(id, ct);
        obra.Actualizar(nombre, activa);
        await VerificarNombreLibre(obra.Nombre, id, ct);
        await repositorio.GuardarAsync(ct);
    }

    public async Task<int> AgregarPlanAsync(int id, string nombre, int? edadMinima, int? edadMaxima, CancellationToken ct)
    {
        var obra = await Buscar(id, ct);
        var plan = obra.AgregarPlan(nombre, edadMinima, edadMaxima);
        await repositorio.GuardarAsync(ct);
        return plan.IdPlan;
    }

    public async Task ActualizarPlanAsync(int id, int idPlan, string nombre, int? edadMinima, int? edadMaxima, bool activo, CancellationToken ct)
    {
        var obra = await Buscar(id, ct);
        var plan = obra.Planes.SingleOrDefault(p => p.IdPlan == idPlan) ?? throw new NoEncontrado("No existe ese plan.");
        plan.Actualizar(nombre, edadMinima, edadMaxima, activo);
        if (obra.Planes.Any(p => p.IdPlan != idPlan && SinAcentos(p.Nombre) == SinAcentos(plan.Nombre)))
            throw new Conflicto("nombre", "Esa obra social ya tiene un plan con ese nombre.");
        await repositorio.GuardarAsync(ct);
    }

    public async Task<IReadOnlyList<PrestacionDto>> PrestacionesAsync(int id, CancellationToken ct)
    {
        await Buscar(id, ct);
        return (await repositorio.PrestacionesAsync(id, ct)).Select(p => new PrestacionDto(p.IdPrestacion, p.Codigo, p.Descripcion, p.Activa)).ToList();
    }

    public async Task<int> CrearPrestacionAsync(int id, string codigo, string descripcion, CancellationToken ct)
    {
        await Buscar(id, ct);
        var prestacion = Prestacion.Crear(id, codigo, descripcion);
        if ((await repositorio.PrestacionesAsync(id, ct)).Any(p => p.Codigo == prestacion.Codigo))
            throw new Conflicto("codigo", "Ya hay una práctica con ese código.");
        repositorio.Agregar(prestacion);
        await repositorio.GuardarAsync(ct);
        return prestacion.IdPrestacion;
    }

    public async Task ActualizarPrestacionAsync(int id, int idPrestacion, string codigo, string descripcion, bool activa, CancellationToken ct)
    {
        var todas = await repositorio.PrestacionesAsync(id, ct);
        var prestacion = todas.SingleOrDefault(p => p.IdPrestacion == idPrestacion) ?? throw new NoEncontrado("No existe esa práctica.");
        prestacion.Actualizar(codigo, descripcion, activa);
        if (todas.Any(p => p.IdPrestacion != idPrestacion && p.Codigo == prestacion.Codigo))
            throw new Conflicto("codigo", "Ya hay una práctica con ese código.");
        await repositorio.GuardarAsync(ct);
    }

    public async Task<IReadOnlyList<ListaResumen>> ListasAsync(int id, CancellationToken ct)
    {
        await Buscar(id, ct);
        return await repositorio.ListasAsync(id, ct);
    }

    public async Task<ListaDetalle> ObtenerListaAsync(int id, int idLista, CancellationToken ct)
    {
        var lista = await BuscarLista(id, idLista, ct);
        var prestaciones = await repositorio.PrestacionesAsync(id, ct);
        var importes = lista.Aranceles.ToLookup(a => a.IdPrestacion);
        // Todas las prácticas activas, y las inactivas que tengan valor en esta lista.
        var filas = prestaciones
            .Where(p => p.Activa || importes.Contains(p.IdPrestacion))
            .OrderBy(p => p.Codigo, StringComparer.Ordinal)
            .Select(p => new FilaArancel(p.IdPrestacion, p.Codigo, p.Descripcion,
                importes[p.IdPrestacion].ToDictionary(a => a.IdPlan, a => a.Importe)))
            .ToList();
        return new ListaDetalle(lista.IdLista, lista.Nombre, lista.VigenteDesde, filas);
    }

    /// <summary>Lista nueva, vacía o con los valores de otra (para actualizar por inflación a mano).</summary>
    public async Task<int> CrearListaAsync(int id, string nombre, DateOnly vigenteDesde, int? copiarDe, CancellationToken ct)
    {
        await Buscar(id, ct);
        var lista = await NuevaLista(id, nombre, vigenteDesde, ct);
        if (copiarDe is int idOrigen)
            foreach (var a in (await BuscarLista(id, idOrigen, ct)).Aranceles)
                lista.FijarImporte(a.IdPrestacion, a.IdPlan, a.Importe);
        repositorio.Agregar(lista);
        await GuardarLista(ct);
        return lista.IdLista;
    }

    public async Task FijarImporteAsync(int id, int idLista, int idPrestacion, int idPlan, decimal? importe, CancellationToken ct)
    {
        var obra = await Buscar(id, ct);
        var lista = await BuscarLista(id, idLista, ct);
        if (obra.Planes.All(p => p.IdPlan != idPlan)) throw new NoEncontrado("No existe ese plan.");
        if ((await repositorio.PrestacionesAsync(id, ct)).All(p => p.IdPrestacion != idPrestacion))
            throw new NoEncontrado("No existe esa práctica.");
        lista.FijarImporte(idPrestacion, idPlan, importe);
        await repositorio.GuardarAsync(ct);
    }

    public async Task BorrarListaAsync(int id, int idLista, CancellationToken ct)
    {
        repositorio.Quitar(await BuscarLista(id, idLista, ct));
        await repositorio.GuardarAsync(ct);
    }

    /// <summary>
    /// Importa una planilla como la de Galeno: una o más tablas con encabezado "Cod. | Detalle | plan | plan…".
    /// Un encabezado con "/" vale para varios planes ("AZUL / BLANCO"). Las prácticas que no estaban en el
    /// catálogo se agregan; los planes tienen que existir (si no, se avisa cuáles faltan y no se carga nada).
    /// </summary>
    public async Task<ResultadoImportacion> ImportarAsync(int id, string nombre, DateOnly vigenteDesde, Stream archivo, CancellationToken ct)
    {
        var obra = await Buscar(id, ct);
        var tablas = PlanillaAranceles.Interpretar(lector.Leer(archivo));

        var planes = new Dictionary<string, PlanObraSocial>();
        var faltan = new List<string>();
        foreach (var nombrePlan in tablas.SelectMany(t => t.Planes).Distinct())
        {
            var plan = obra.Planes.FirstOrDefault(p => SinAcentos(p.Nombre) == SinAcentos(nombrePlan));
            if (plan is null) faltan.Add(nombrePlan);
            else planes[nombrePlan] = plan;
        }
        if (faltan.Count > 0)
            throw new ErrorDeValidacion("archivo",
                $"La planilla tiene planes que {obra.Nombre} no tiene cargados: {string.Join(", ", faltan)}. Agregalos (o corregí el nombre) y volvé a importar.");

        var lista = await NuevaLista(id, nombre, vigenteDesde, ct);
        var prestaciones = (await repositorio.PrestacionesAsync(id, ct)).ToDictionary(p => p.Codigo);
        var nuevas = new List<Prestacion>();
        foreach (var fila in tablas.SelectMany(t => t.Filas))
        {
            if (!prestaciones.TryGetValue(fila.Codigo, out var prestacion))
            {
                prestacion = Prestacion.Crear(id, fila.Codigo, fila.Descripcion);
                prestaciones[fila.Codigo] = prestacion;
                nuevas.Add(prestacion);
                repositorio.Agregar(prestacion);
            }
        }
        // Las prácticas nuevas necesitan su id antes de poner valores.
        if (nuevas.Count > 0) await repositorio.GuardarAsync(ct);

        foreach (var tabla in tablas)
            foreach (var fila in tabla.Filas)
                foreach (var (nombrePlan, importe) in fila.Importes)
                    lista.FijarImporte(prestaciones[fila.Codigo].IdPrestacion, planes[nombrePlan].IdPlan, importe);
        repositorio.Agregar(lista);
        await GuardarLista(ct);

        return new ResultadoImportacion(lista.IdLista, tablas.SelectMany(t => t.Filas).Select(f => f.Codigo).Distinct().Count(),
            nuevas.Count, lista.Aranceles.Count, planes.Values.Select(p => p.Nombre).Distinct().ToList());
    }

    private async Task<ListaArancel> NuevaLista(int id, string nombre, DateOnly vigenteDesde, CancellationToken ct)
    {
        var lista = ListaArancel.Crear(id, nombre, vigenteDesde, usuaria.IdUsuario, HoraArgentina.Ahora(reloj));
        if (await repositorio.ExisteVigenciaAsync(id, vigenteDesde, ct))
            throw new Conflicto("vigenteDesde", "Ya hay una lista que empieza ese día. Borrala o elegí otra fecha.");
        return lista;
    }

    private async Task GuardarLista(CancellationToken ct)
    {
        try
        {
            await repositorio.GuardarAsync(ct);
        }
        catch (Conflicto)
        {
            // Dos cargas simultáneas con la misma fecha: la base decide.
            throw new Conflicto("vigenteDesde", "Ya hay una lista que empieza ese día. Borrala o elegí otra fecha.");
        }
    }

    private async Task<ObraSocial> Buscar(int id, CancellationToken ct) =>
        await repositorio.ObtenerAsync(id, ct) ?? throw new NoEncontrado("No existe esa obra social.");

    private async Task<ListaArancel> BuscarLista(int id, int idLista, CancellationToken ct) =>
        await repositorio.ObtenerListaAsync(id, idLista, ct) ?? throw new NoEncontrado("No existe esa lista.");

    private async Task VerificarNombreLibre(string nombre, int? exceptoId, CancellationToken ct)
    {
        if (await repositorio.ExisteNombreAsync(nombre, exceptoId, ct))
            throw new Conflicto("nombre", "Ya hay una obra social con ese nombre.");
    }

    private static string SinAcentos(string texto) =>
        new string(texto.Trim().Normalize(System.Text.NormalizationForm.FormD)
            .Where(c => System.Globalization.CharUnicodeInfo.GetUnicodeCategory(c) != System.Globalization.UnicodeCategory.NonSpacingMark)
            .ToArray()).ToUpperInvariant();

    private static ObraSocialDto Dto(ObraSocial o) => new(o.IdObraSocial, o.Nombre, o.Activa,
        o.Planes.OrderBy(p => p.Nombre).Select(p => new PlanDto(p.IdPlan, p.Nombre, p.EdadMinima, p.EdadMaxima, p.Activo)).ToList());
}
