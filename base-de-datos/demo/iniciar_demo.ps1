# Abre el sistema contra la base de DEMO: la API y la pantalla, cada una en su ventana, y el navegador.
# Para cerrar, cerrar las dos ventanas. La base se arma antes con preparar_demo.ps1.
param(
    [string]$Servidor = '.\SQLEXPRESS',
    [string]$Base = 'SistemaOdontologico_Demo'
)

$ErrorActionPreference = 'Stop'
if ($Base -notlike '*Demo*') { throw "Este script es solo para la base de demo." }

# Las ventanas nuevas heredan el PATH de esta consola: se recarga el de Windows para que encuentren dotnet y npm
# aunque se hayan instalado después de abrirla.
$env:Path = [Environment]::GetEnvironmentVariable('Path', 'Machine') + ';' + [Environment]::GetEnvironmentVariable('Path', 'User')

$raiz = Resolve-Path (Join-Path $PSScriptRoot '..\..')
$cadena = "Server=$Servidor;Database=$Base;Integrated Security=true;TrustServerCertificate=true"

$api = "`$host.UI.RawUI.WindowTitle = 'Sistema odonto - API (demo)'; " +
       "`$env:ConnectionStrings__SistemaOdontologico = '$cadena'; " +
       "dotnet run --project '$raiz\src\SistemaOdonto.Api' --launch-profile http"
Start-Process powershell -ArgumentList '-NoExit', '-Command', $api

$pantalla = "`$host.UI.RawUI.WindowTitle = 'Sistema odonto - pantalla (demo)'; " +
            "Set-Location '$raiz\frontend'; if (-not (Test-Path node_modules)) { npm install }; npm run dev"
Start-Process powershell -ArgumentList '-NoExit', '-Command', $pantalla

Write-Host 'Abriendo http://localhost:5173 (la API tarda unos segundos en arrancar)...'
Start-Sleep -Seconds 8
Start-Process 'http://localhost:5173'
