<#
  Prueba de restauración
  ----------------------
  Un backup que nunca se restauró no está probado. Este script:
  1. Toma el backup más reciente de la carpeta.
  2. Lo restaura como una base APARTE (SistemaOdontologico_Restaurada), sin tocar la real.
  3. Compara la cantidad de filas de cada tabla con la base real.
  4. Borra la base restaurada.

  Conviene correrlo una vez por mes, o después de cambiar algo de los backups.
  Si se hicieron cambios en la base real después del backup, las cantidades
  pueden diferir y eso es esperable: el script muestra las diferencias.
#>
param(
    [string]$Instancia = '.\SQLEXPRESS',
    [string]$Base = 'SistemaOdontologico',
    [string]$Carpeta = 'C:\BackupsOdonto'
)

$ErrorActionPreference = 'Stop'
$prueba = "$($Base)_Restaurada"

$backup = Get-ChildItem $Carpeta -Filter "$($Base)_*.bak" | Sort-Object LastWriteTime -Descending | Select-Object -First 1
if (-not $backup) { throw "No hay backups en $Carpeta." }
Write-Output "Backup: $($backup.Name)"

# Los archivos de la base restaurada van a la carpeta de datos de la instancia, con otro nombre.
$datos = (& sqlcmd -S $Instancia -E -C -h -1 -W -Q "SET NOCOUNT ON; SELECT CAST(SERVERPROPERTY('InstanceDefaultDataPath') AS nvarchar(400));" | Select-Object -First 1).Trim()

# Nombres lógicos de los archivos dentro del backup (datos y log).
$lista = & sqlcmd -S $Instancia -E -C -h -1 -W -s '|' -Q "SET NOCOUNT ON; RESTORE FILELISTONLY FROM DISK = N'$($backup.FullName)';"
$move = foreach ($fila in $lista | Where-Object { $_ -match '\|' }) {
    $c = $fila -split '\|'
    $ext = if ($c[2] -eq 'L') { 'ldf' } else { 'mdf' }
    "MOVE N'$($c[0])' TO N'$datos$($prueba)_$($c[0]).$ext'"
}

& sqlcmd -S $Instancia -E -C -b -Q "RESTORE DATABASE [$prueba] FROM DISK = N'$($backup.FullName)' WITH $($move -join ', '), RECOVERY;" | Out-Null
if ($LASTEXITCODE -ne 0) { throw 'La restauración falló.' }
Write-Output "Restaurada como $prueba."

try {
    $q = "SET NOCOUNT ON; SELECT t.name COLLATE DATABASE_DEFAULT, SUM(p.rows) FROM sys.tables t JOIN sys.partitions p ON p.object_id = t.object_id AND p.index_id IN (0,1) GROUP BY t.name ORDER BY t.name;"
    $real = & sqlcmd -S $Instancia -E -C -h -1 -W -s '|' -d $Base -Q $q
    $rest = & sqlcmd -S $Instancia -E -C -h -1 -W -s '|' -d $prueba -Q $q
    $dif = Compare-Object $real $rest
    if ($dif) {
        Write-Output 'Diferencias (=> en el backup, <= en la base real):'
        $dif | ForEach-Object { "  $($_.SideIndicator) $($_.InputObject)" }
    } else {
        Write-Output "OK: las $(@($real).Count) tablas tienen la misma cantidad de filas que la base real."
    }
}
finally {
    & sqlcmd -S $Instancia -E -C -Q "ALTER DATABASE [$prueba] SET SINGLE_USER WITH ROLLBACK IMMEDIATE; DROP DATABASE [$prueba];" | Out-Null
    Write-Output "Base $prueba borrada."
}
