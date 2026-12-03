<#
  Backup diario de la base SistemaOdontologico
  --------------------------------------------
  1. Hace un backup completo a un archivo con fecha y hora.
  2. Lo verifica (RESTORE VERIFYONLY con CHECKSUM): que el archivo se pueda leer entero.
  3. Borra los backups con más de -DiasAConservar días.
  4. Anota todo en backup.log, en la misma carpeta.

  Lo corre el Programador de tareas de Windows (ver programar_backup.ps1).
  Si algo falla, termina con código 1 y el error queda en el log.

  Ojo: el archivo lo escribe el servicio de SQL Server, no tu usuario. Por eso la
  carpeta tiene que darle permiso a NT Service\MSSQL$SQLEXPRESS (lo hace
  programar_backup.ps1).
#>
param(
    [string]$Instancia = '.\SQLEXPRESS',
    [string]$Base = 'SistemaOdontologico',
    [string]$Carpeta = 'C:\BackupsOdonto',
    [int]$DiasAConservar = 14
)

$ErrorActionPreference = 'Stop'
$log = Join-Path $Carpeta 'backup.log'

function Write-Log([string]$texto) {
    $linea = '{0:yyyy-MM-dd HH:mm:ss}  {1}' -f (Get-Date), $texto
    Add-Content -Path $log -Value $linea -Encoding UTF8
    Write-Output $linea
}

function Invoke-Sql([string]$consulta) {
    # -b: sqlcmd termina con error si la consulta falla
    $salida = & sqlcmd -S $Instancia -E -C -b -Q $consulta 2>&1
    if ($LASTEXITCODE -ne 0) { throw ($salida -join ' ') }
}

try {
    if (-not (Test-Path $Carpeta)) { throw "No existe la carpeta $Carpeta. Correr antes programar_backup.ps1." }

    $archivo = Join-Path $Carpeta ('{0}_{1:yyyyMMdd_HHmm}.bak' -f $Base, (Get-Date))

    Invoke-Sql "BACKUP DATABASE [$Base] TO DISK = N'$archivo' WITH CHECKSUM, INIT, NAME = N'$Base backup completo';"
    Invoke-Sql "RESTORE VERIFYONLY FROM DISK = N'$archivo' WITH CHECKSUM;"
    $mb = [math]::Round((Get-Item $archivo).Length / 1MB, 1)
    Write-Log "OK  backup verificado: $archivo ($mb MB)"

    $limite = (Get-Date).AddDays(-$DiasAConservar)
    Get-ChildItem $Carpeta -Filter "$($Base)_*.bak" |
        Where-Object { $_.LastWriteTime -lt $limite } |
        ForEach-Object {
            Remove-Item $_.FullName
            Write-Log "    borrado backup viejo: $($_.Name)"
        }
    exit 0
}
catch {
    Write-Log "ERROR  $($_.Exception.Message)"
    exit 1
}
