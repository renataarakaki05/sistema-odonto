<#
  Programa el backup diario (se corre una sola vez, en la PC del consultorio)
  --------------------------------------------------------------------------
  1. Crea la carpeta de backups y le da permiso de escritura al servicio de SQL Server.
  2. Copia backup.ps1 a esa carpeta, así la tarea no depende de dónde esté el repositorio.
  3. Crea la tarea "Backup SistemaOdontologico" en el Programador de tareas:
     todos los días a la hora indicada, con el usuario actual.
     Si la PC estaba apagada a esa hora, corre apenas se prenda.

  Para sacarla:  Unregister-ScheduledTask -TaskName 'Backup SistemaOdontologico'
#>
param(
    [string]$Carpeta = 'C:\BackupsOdonto',
    [string]$Hora = '20:00',
    [string]$CuentaServicio = 'NT Service\MSSQL$SQLEXPRESS'
)

$ErrorActionPreference = 'Stop'

New-Item -ItemType Directory -Force -Path $Carpeta | Out-Null
# (OI)(CI)M = modificar, heredado por archivos y subcarpetas.
& icacls $Carpeta /grant "$($CuentaServicio):(OI)(CI)M" | Out-Null
if ($LASTEXITCODE -ne 0) { throw "No se pudo dar permiso a $CuentaServicio sobre $Carpeta." }

$script = Join-Path $Carpeta 'backup.ps1'
Copy-Item (Join-Path $PSScriptRoot 'backup.ps1') $script -Force

$accion = New-ScheduledTaskAction -Execute 'powershell.exe' `
    -Argument "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$script`" -Carpeta `"$Carpeta`""
$disparador = New-ScheduledTaskTrigger -Daily -At $Hora
$config = New-ScheduledTaskSettingsSet -StartWhenAvailable -ExecutionTimeLimit (New-TimeSpan -Hours 1)

Register-ScheduledTask -TaskName 'Backup SistemaOdontologico' -Action $accion -Trigger $disparador `
    -Settings $config -Description 'Backup diario de la base del consultorio (ver backup.log en la carpeta).' -Force | Out-Null

Write-Output "Tarea programada: todos los días a las $Hora. Backups en $Carpeta."
