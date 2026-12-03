using System.Data.Common;
using Microsoft.EntityFrameworkCore.Diagnostics;
using SistemaOdonto.Aplicacion;

namespace SistemaOdonto.Infraestructura.Datos;

/// <summary>
/// Cada vez que EF abre una conexión, le dice a SQL Server quién es la usuaria
/// (<c>SESSION_CONTEXT('IdUsuario')</c>). Los triggers de turnos, cargos y pagos lo usan para el
/// historial y la auditoría, y rechazan el cambio (error 50007) si no está.
/// </summary>
/// <remarks>
/// Se marca de solo lectura: ni un error de la aplicación ni una inyección SQL pueden cambiarlo
/// durante esa conexión. Al devolverla al pool, SQL Server lo borra (sp_reset_connection).
/// </remarks>
public sealed class UsuarioEnLaSesionSql(IUsuarioActual? usuaria) : DbConnectionInterceptor
{
    public override void ConnectionOpened(DbConnection conexion, ConnectionEndEventData datos)
    {
        using var comando = Comando(conexion);
        comando?.ExecuteNonQuery();
    }

    public override async Task ConnectionOpenedAsync(DbConnection conexion, ConnectionEndEventData datos, CancellationToken ct = default)
    {
        await using var comando = Comando(conexion);
        if (comando is not null) await comando.ExecuteNonQueryAsync(ct);
    }

    private DbCommand? Comando(DbConnection conexion)
    {
        if (usuaria?.IdUsuarioSiHay is not { } id) return null;

        var comando = conexion.CreateCommand();
        comando.CommandText = "EXEC sp_set_session_context @key = N'IdUsuario', @value = @id, @read_only = 1;";
        var parametro = comando.CreateParameter();
        parametro.ParameterName = "@id";
        parametro.Value = id;
        comando.Parameters.Add(parametro);
        return comando;
    }
}
