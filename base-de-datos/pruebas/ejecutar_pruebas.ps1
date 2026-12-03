# Ejecuta las suites de pruebas (NN_prueba_*.sql) sobre una base y resume los resultados.
# Las suites hacen "USE SistemaOdontologico"; acá se reemplaza por la base indicada, así se
# pueden correr sobre una copia sin tocar la real.
#
# Ejemplos:
#   .\ejecutar_pruebas.ps1                                       (base real, autenticación de Windows)
#   .\ejecutar_pruebas.ps1 -Base SistemaOdontologico_Verif
#   .\ejecutar_pruebas.ps1 -Servidor localhost -Usuario sa -Clave $env:CLAVE_SA -DatosMinimos   (CI)
#
# -DatosMinimos carga datos_minimos.sql antes (para una base recién creada y vacía).
# Sale con código 1 si alguna prueba falla o alguna suite da error.
param(
    [string]$Servidor = '.\SQLEXPRESS',
    [string]$Base = 'SistemaOdontologico',
    [string]$Usuario,
    [string]$Clave,
    [switch]$DatosMinimos
)

$ErrorActionPreference = 'Stop'
$opciones = New-Object System.Collections.Generic.List[string]
$opciones.AddRange([string[]]@('-S', $Servidor, '-C', '-I', '-b'))
if ($Usuario) { $opciones.AddRange([string[]]@('-U', $Usuario, '-P', $Clave)) } else { $opciones.Add('-E') }
# El sqlcmd de Windows necesita -f 65001 para leer UTF-8; go-sqlcmd (Linux) ya lo hace y no acepta -f.
if (-not $IsLinux -and -not $IsMacOS) { $opciones.AddRange([string[]]@('-f', '65001')) }
$opciones = $opciones.ToArray()

if ($DatosMinimos) {
    $salida = & sqlcmd @opciones -d $Base -i (Join-Path $PSScriptRoot 'datos_minimos.sql') 2>&1 | Out-String
    if ($LASTEXITCODE -ne 0) {
        Write-Output $salida
        if ($env:GITHUB_ACTIONS) { Write-Output "::error title=datos_minimos.sql::$(($salida.Trim() -split "`r?`n" | Select-Object -First 5) -join '%0A')" }
        exit 1
    }
}
$temporal = Join-Path ([IO.Path]::GetTempPath()) "pruebas_$([guid]::NewGuid().ToString('N'))"
New-Item -ItemType Directory $temporal | Out-Null

$totalOk = 0; $totalFallas = 0; $errores = 0
try {
    foreach ($suite in Get-ChildItem $PSScriptRoot -Filter '*_prueba_*.sql' | Where-Object { $_.Name -match '^\d{2}_' } | Sort-Object Name) {
        $texto = [IO.File]::ReadAllText($suite.FullName) -replace '(?im)^(\s*USE\s+)SistemaOdontologico\s*;', "`$1[$Base];"
        $copia = Join-Path $temporal $suite.Name
        [IO.File]::WriteAllText($copia, $texto, (New-Object Text.UTF8Encoding $false))

        $salida = & sqlcmd @opciones -i $copia 2>&1 | Out-String
        $codigo = $LASTEXITCODE
        $ok = ([regex]::Matches($salida, '\bOK\b')).Count
        $fallas = ([regex]::Matches($salida, '\bFALLA\b')).Count
        $totalOk += $ok; $totalFallas += $fallas
        if ($codigo -ne 0 -or $ok -eq 0) { $errores++ }
        Write-Output ("{0,-34} OK: {1,3}   FALLA: {2}   (sqlcmd: {3})" -f $suite.Name, $ok, $fallas, $codigo)
        if ($fallas -gt 0 -or $codigo -ne 0 -or $ok -eq 0) {
            Write-Output $salida
            if ($env:GITHUB_ACTIONS) {
                # Anotación de GitHub Actions: se ve en el resumen del run sin abrir los logs.
                $detalle = ($salida -split "`r?`n" | Where-Object { $_ -match 'FALLA|Msg \d+|Sqlcmd|rror' } |
                    ForEach-Object { ($_ -replace '\s{2,}', ' ').Trim() } | Select-Object -First 10) -join '%0A'
                Write-Output "::error title=$($suite.Name)::$detalle"
            }
        }
    }
}
finally {
    Remove-Item $temporal -Recurse -Force
}

Write-Output "Total: $totalOk OK, $totalFallas con falla, $errores suites con error."
if ($totalFallas -gt 0 -or $errores -gt 0) { exit 1 }
