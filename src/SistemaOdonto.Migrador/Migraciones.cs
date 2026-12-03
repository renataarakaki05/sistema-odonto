using System.Reflection;
using System.Text.RegularExpressions;
using DbUp;
using DbUp.Builder;
using DbUp.Engine;
using DbUp.Helpers;
using Microsoft.Data.SqlClient;

namespace SistemaOdonto.Migrador;

/// <summary>
/// Aplica los scripts de base-de-datos/ (embebidos en el ensamblado) sobre una base.
/// - Base vacía: ejecuta 01_esquema_actual.sql (ya trae todas las migraciones) y registra
///   las migraciones como aplicadas.
/// - Base con historial: ejecuta solo las migraciones que falten, en orden.
/// - Base armada a mano, sin historial: solo con --marcar-existentes, que registra las
///   migraciones como aplicadas sin ejecutarlas.
/// </summary>
public static partial class Migraciones
{
    public const string EsquemaHistorial = "control";
    public const string TablaHistorial = "MigracionAplicada";
    public const string ScriptEsquema = "Scripts.01_esquema_actual.sql";

    static readonly Assembly Ensamblado = typeof(Migraciones).Assembly;

    [GeneratedRegex(@"^Scripts\.(\d{2})_migracion_[^.]+\.sql$")]
    private static partial Regex PatronMigracion();

    public static bool EsMigracion(string nombreScript) => PatronMigracion().IsMatch(nombreScript);

    public static int NumeroDeMigracion(string nombreScript) =>
        int.Parse(PatronMigracion().Match(nombreScript).Groups[1].Value);

    [GeneratedRegex(@"Incluye las migraciones 02 a (\d{2})\.")]
    private static partial Regex PatronEncabezadoEsquema();

    /// <summary>Número de la última migración que ya trae 01_esquema_actual.sql, según su encabezado.</summary>
    public static int UltimaMigracionIncluidaEnEsquema()
    {
        using var flujo = Ensamblado.GetManifestResourceStream(ScriptEsquema)
            ?? throw new InvalidOperationException($"Falta el recurso {ScriptEsquema}.");
        using var lector = new StreamReader(flujo);
        var coincidencia = PatronEncabezadoEsquema().Match(lector.ReadToEnd());
        if (!coincidencia.Success)
            throw new InvalidOperationException("El encabezado de 01_esquema_actual.sql no dice qué migraciones incluye.");
        return int.Parse(coincidencia.Groups[1].Value);
    }

    public static IReadOnlyList<string> ScriptsEmbebidos() =>
        Ensamblado.GetManifestResourceNames().Where(n => n.StartsWith("Scripts.")).Order(StringComparer.Ordinal).ToList();

    public static int Ejecutar(string cadena, bool crearBase, bool marcarExistentes, Action<string> log)
    {
        if (crearBase)
            CrearBaseSiNoExiste(cadena, log);

        bool hayHistorial, hayTablas;
        using (var cn = new SqlConnection(cadena))
        {
            cn.Open();
            using var cmd = cn.CreateCommand();
            cmd.CommandText = $"""
                IF SCHEMA_ID('{EsquemaHistorial}') IS NULL EXEC('CREATE SCHEMA {EsquemaHistorial}');
                SELECT CAST(CASE WHEN OBJECT_ID('{EsquemaHistorial}.{TablaHistorial}') IS NULL THEN 0 ELSE 1 END AS bit),
                       CAST(CASE WHEN EXISTS (SELECT 1 FROM sys.tables WHERE schema_id = SCHEMA_ID('dbo')) THEN 1 ELSE 0 END AS bit);
                """;
            using var lector = cmd.ExecuteReader();
            lector.Read();
            hayHistorial = lector.GetBoolean(0);
            hayTablas = lector.GetBoolean(1);
        }

        if (!hayHistorial)
        {
            if (!hayTablas)
            {
                log("Base vacía: se crea el esquema completo desde 01_esquema_actual.sql.");
                var incluidaHasta = UltimaMigracionIncluidaEnEsquema();
                if (!Exito(Constructor(cadena, n => n == ScriptEsquema).JournalTo(new NullJournal()).Build().PerformUpgrade(), log))
                    return 1;
                // 01 puede estar atrasado respecto de las migraciones (se reexporta después de aplicarlas):
                // solo se marcan las que ya trae; las posteriores se ejecutan abajo.
                if (!Exito(Constructor(cadena, n => EsMigracion(n) && NumeroDeMigracion(n) <= incluidaHasta).Build().MarkAsExecuted(), log))
                    return 1;
            }
            else if (!marcarExistentes)
            {
                log("La base ya tiene tablas pero no tiene historial de migraciones. Si tiene aplicadas " +
                    "todas las migraciones del repositorio, ejecutar de nuevo con --marcar-existentes.");
                return 1;
            }
            else
            {
                log("Se registran las migraciones existentes como aplicadas, sin ejecutarlas.");
                if (!Exito(Constructor(cadena, EsMigracion).Build().MarkAsExecuted(), log))
                    return 1;
            }
        }

        var motor = Constructor(cadena, EsMigracion).Build();
        var pendientes = motor.GetScriptsToExecute();
        log(pendientes.Count == 0 ? "La base está al día." : $"Migraciones pendientes: {pendientes.Count}.");
        return Exito(motor.PerformUpgrade(), log) ? 0 : 1;
    }

    static UpgradeEngineBuilder Constructor(string cadena, Func<string, bool> filtro) =>
        DeployChanges.To.SqlDatabase(cadena)
            .WithScriptsEmbeddedInAssembly(Ensamblado, filtro)
            .WithPreprocessor(new QuitarSeleccionDeBase())
            .WithVariablesDisabled()
            .JournalToSqlTable(EsquemaHistorial, TablaHistorial)
            .WithExecutionTimeout(TimeSpan.FromMinutes(5))
            .LogToConsole();

    static bool Exito(DatabaseUpgradeResult resultado, Action<string> log)
    {
        if (!resultado.Successful)
            log($"Falló {resultado.ErrorScript?.Name}: {resultado.Error.Message}");
        return resultado.Successful;
    }

    static void CrearBaseSiNoExiste(string cadena, Action<string> log)
    {
        var datos = new SqlConnectionStringBuilder(cadena);
        var nombre = datos.InitialCatalog;
        datos.InitialCatalog = "master";
        using var cn = new SqlConnection(datos.ConnectionString);
        cn.Open();
        using var cmd = cn.CreateCommand();
        cmd.CommandText = """
            IF DB_ID(@nombre) IS NULL
            BEGIN
                DECLARE @sql nvarchar(400) = N'CREATE DATABASE ' + QUOTENAME(@nombre) + N' COLLATE Modern_Spanish_CI_AS';
                EXEC (@sql);
                SELECT 1;
            END
            ELSE SELECT 0;
            """;
        cmd.Parameters.AddWithValue("@nombre", nombre);
        var creada = (int)cmd.ExecuteScalar()! == 1;
        log(creada ? $"Base {nombre} creada." : $"La base {nombre} ya existía.");
    }
}

/// <summary>
/// Los scripts se escribieron para sqlcmd y traen "CREATE DATABASE"/"USE SistemaOdontologico".
/// El migrador ya está conectado a la base correcta (que puede tener otro nombre, y en
/// Azure SQL no existe USE), así que esas líneas se quitan.
/// </summary>
public sealed partial class QuitarSeleccionDeBase : IScriptPreprocessor
{
    [GeneratedRegex(@"^[ \t]*(CREATE[ \t]+DATABASE|USE)[ \t]+\[?SistemaOdontologico\]?[ \t]*;?[ \t]*\r?$", RegexOptions.IgnoreCase | RegexOptions.Multiline)]
    private static partial Regex Patron();

    public string Process(string contents) => Patron().Replace(contents, "");
}
