<#
  Exporta la estructura de la base a base-de-datos/01_esquema_actual.sql
  ----------------------------------------------------------------------
  Se corre después de aplicar cada migración, para que 01 siempre cree la base
  tal como está. Solo estructura: nunca datos (el repositorio es público).

  Usa SMO (viene con el módulo SQLPS de SQL Server). Tarda unos minutos.
    - Tablas con sus restricciones, índices y triggers: Scripter con dependencias.
    - Vistas en orden de dependencia y procedimientos: uno por uno.
    - Roles y permisos: se generan desde sys.database_permissions.

  Después conviene verificar que el archivo crea la base completa (ver docs/operacion.md).
#>
param(
    [string]$Instancia = '.\SQLEXPRESS',
    [string]$Base = 'SistemaOdontologico'
)

$ErrorActionPreference = 'Stop'
$raiz = Split-Path $PSScriptRoot -Parent          # base-de-datos/
$destino = Join-Path $raiz '01_esquema_actual.sql'

Import-Module SQLPS -DisableNameChecking -WarningAction SilentlyContinue | Out-Null
Set-Location $raiz   # SQLPS deja la consola en SQLSERVER:\

$srv = New-Object Microsoft.SqlServer.Management.Smo.Server $Instancia
$db = $srv.Databases[$Base]
$scr = New-Object Microsoft.SqlServer.Management.Smo.Scripter $srv
$o = $scr.Options
$o.ScriptSchema = $true; $o.ScriptData = $false; $o.DriAll = $true; $o.Indexes = $true
$o.Triggers = $true; $o.Default = $true; $o.IncludeHeaders = $false
$o.WithDependencies = $true; $o.NoCollation = $true

$ultima = Get-ChildItem $raiz -Filter '*_migracion_*.sql' | Where-Object { $_.Name -match '^\d{2}_' } | Sort-Object Name | Select-Object -Last 1
$nroUltima = $ultima.Name.Substring(0, 2)

$out = New-Object System.Collections.Generic.List[string]
$out.Add("-- Esquema actual de $Base, exportado desde $Instancia el $(Get-Date -Format 'yyyy-MM-dd HH:mm').")
$out.Add("-- Generado automaticamente a partir de la base real (solo estructura, sin datos).")
$out.Add("-- Incluye las migraciones 02 a $nroUltima.")
$out.Add("-- No ejecutar sobre la base existente: crea todo desde cero.")
$out.Add("")
$out.Add("CREATE DATABASE $Base;"); $out.Add("GO"); $out.Add("USE $Base;"); $out.Add("GO"); $out.Add("")

function Add-Script($lineas) {
    foreach ($l in $lineas) {
        if ($l -match 'Cannot script Unresolved Entities') { continue }
        $out.Add($l.TrimEnd()); $out.Add('GO'); $out.Add('')
    }
}

# Tablas (con restricciones, índices y triggers), en orden de dependencias.
$tablas = [Microsoft.SqlServer.Management.Smo.SqlSmoObject[]]@($db.Tables | Where-Object { -not $_.IsSystemObject -and $_.Schema -ne 'control' })
Add-Script $scr.EnumScript($tablas)

$po = New-Object Microsoft.SqlServer.Management.Smo.ScriptingOptions
$po.IncludeHeaders = $false

# Vistas. Las que usa algún trigger ya las incluyó el Scripter (por dependencias,
# antes de la tabla del trigger); acá van solo las que faltan, en orden de
# dependencia: saldo -> deuda -> alerta.
$vistas = @('vw_SaldoCargo', 'vw_DeudaPaciente', 'vw_AlertaDeuda', 'vw_TransferenciaSinFactura', 'vw_OdontogramaActual') |
    Where-Object { $db.Views[$_] }
$texto = $out -join "`n"
function Test-Incluida([string]$nombre) { $texto -match "CREATE\s+VIEW\s+(\[dbo\]\.)?\[?$nombre\]?\s" }
foreach ($n in $vistas) {
    if (-not (Test-Incluida $n)) { Add-Script $db.Views[$n].Script($po) }
}
$otras = $db.Views | Where-Object { -not $_.IsSystemObject -and $_.Name -notin $vistas -and -not (Test-Incluida $_.Name) }
if ($otras) { throw "Hay vistas nuevas ($($otras.Name -join ', ')): agregarlas al orden de este script." }

foreach ($p in ($db.StoredProcedures | Where-Object { -not $_.IsSystemObject })) { Add-Script $p.Script($po) }

# Datos de referencia: filas que el sistema necesita para funcionar y que no son
# datos de pacientes (por ejemplo, las versiones del cuestionario médico).
# Nunca agregar acá tablas con datos personales: este archivo va a un repositorio público.
$tablasReferencia = @('VersionFormularioMedico', 'PiezaDental') | Where-Object { $db.Tables[$_] }
$sd = New-Object Microsoft.SqlServer.Management.Smo.Scripter $srv
$sd.Options.ScriptSchema = $false; $sd.Options.ScriptData = $true; $sd.Options.IncludeHeaders = $false
foreach ($n in $tablasReferencia) {
    $tabla = [Microsoft.SqlServer.Management.Smo.SqlSmoObject[]]@($db.Tables[$n])
    $filas = @($sd.EnumScript($tabla))
    if ($filas.Count -gt 0) {
        $out.Add("-- Datos de referencia: $n")
        foreach ($l in $filas) { $out.Add($l.TrimEnd()) }
        $out.Add('GO'); $out.Add('')
    }
}

# Roles propios y sus permisos.
$sqlPermisos = @"
SET NOCOUNT ON;
SELECT Texto FROM (
    -- Primero los roles, después los permisos.
    -- COLLATE DATABASE_DEFAULT: los nombres del catálogo usan otra intercalación que la base.
    SELECT 1 AS Orden, CONCAT('CREATE ROLE ', QUOTENAME(name) COLLATE DATABASE_DEFAULT, ';') AS Texto
    FROM sys.database_principals
    WHERE type = 'R' AND is_fixed_role = 0 AND name <> 'public'
    UNION ALL
    SELECT 2, CONCAT(p.state_desc COLLATE DATABASE_DEFAULT, ' ', p.permission_name COLLATE DATABASE_DEFAULT, ' ON ',
           CASE p.class WHEN 3 THEN CONCAT('SCHEMA::', QUOTENAME(SCHEMA_NAME(p.major_id)) COLLATE DATABASE_DEFAULT)
                        ELSE CONCAT(QUOTENAME(OBJECT_SCHEMA_NAME(p.major_id)) COLLATE DATABASE_DEFAULT, '.',
                                    QUOTENAME(OBJECT_NAME(p.major_id)) COLLATE DATABASE_DEFAULT) END,
           ' TO ', QUOTENAME(r.name) COLLATE DATABASE_DEFAULT, ';')
    FROM sys.database_permissions p
    INNER JOIN sys.database_principals r ON r.principal_id = p.grantee_principal_id
    WHERE r.type = 'R' AND r.is_fixed_role = 0 AND r.name <> 'public' AND p.class IN (1, 3)
) x
ORDER BY Orden, Texto;
"@
$permisos = & sqlcmd -S $Instancia -E -C -b -h -1 -W -d $Base -Q $sqlPermisos
if ($LASTEXITCODE -ne 0) { throw "No se pudieron leer los permisos: $permisos" }
$permisos = @($permisos | Where-Object { $_ -match '\S' })
if ($permisos) {
    $out.Add('-- Roles y permisos (ver 07_migracion_rol_aplicacion.sql)')
    foreach ($l in $permisos) { $out.Add($l) }
    $out.Add('GO'); $out.Add('')
}

[IO.File]::WriteAllLines($destino, $out, (New-Object Text.UTF8Encoding $true))
Write-Output "Exportado: $destino ($($out.Count) lineas)"
