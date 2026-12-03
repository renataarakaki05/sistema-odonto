# Arma una base de DEMO con datos ficticios para mostrar el sistema (nunca toca la base real).
#
#   .\base-de-datos\demo\preparar_demo.ps1                 crea SistemaOdontologico_Demo
#   .\base-de-datos\demo\preparar_demo.ps1 -Reemplazar     la borra y la arma de nuevo (para repetir la demo)
#
# Pasos: crea la base con el migrador, crea a la odontóloga y a la recepcionista (pide la contraseña de cada
# una, mínimo 12 caracteres) y carga datos_demo.sql.
# Después, .\base-de-datos\demo\iniciar_demo.ps1 abre la API y la pantalla apuntando a esta base.
param(
    [string]$Servidor = '.\SQLEXPRESS',
    [string]$Base = 'SistemaOdontologico_Demo',
    [switch]$Reemplazar,
    # Solo para pruebas automáticas: la misma contraseña para las dos usuarias. Sin esto, se pide en pantalla.
    [string]$Clave
)

$ErrorActionPreference = 'Stop'
if ($Base -notlike '*Demo*') { throw "La base de demo tiene que tener 'Demo' en el nombre (para no pisar la real)." }

# Con el sistema abierto no se puede compilar (los archivos están en uso): se avisa antes de borrar nada.
if (Get-Process -Name 'SistemaOdonto.Api' -ErrorAction SilentlyContinue) {
    Write-Host ''
    Write-Host 'El sistema está abierto. Cerrá las ventanas "Sistema odonto - API" y "Sistema odonto - pantalla"' -ForegroundColor Yellow
    Write-Host 'y volvé a empezar.' -ForegroundColor Yellow
    exit 1
}

# Las herramientas pueden haberse instalado después de abrir esta consola: se recarga el PATH de Windows.
$env:Path = [Environment]::GetEnvironmentVariable('Path', 'Machine') + ';' + [Environment]::GetEnvironmentVariable('Path', 'User')

$raiz = Resolve-Path (Join-Path $PSScriptRoot '..\..')
$cadena = "Server=$Servidor;Database=$Base;Integrated Security=true;TrustServerCertificate=true"
$sql = @('-S', $Servidor, '-E', '-C', '-I', '-b', '-f', '65001')

$existe = & sqlcmd @sql -h -1 -Q "SET NOCOUNT ON; SELECT COUNT(*) FROM sys.databases WHERE name = N'$Base'"
if ([int]"$existe".Trim() -gt 0) {
    if (-not $Reemplazar) { throw "La base $Base ya existe. Para borrarla y armarla de nuevo: -Reemplazar" }
    Write-Host "Borrando $Base..."
    & sqlcmd @sql -Q "ALTER DATABASE [$Base] SET SINGLE_USER WITH ROLLBACK IMMEDIATE; DROP DATABASE [$Base];"
    if ($LASTEXITCODE -ne 0) { throw 'No se pudo borrar la base de demo.' }
}

Write-Host 'Compilando...'
dotnet build (Join-Path $raiz 'src\SistemaOdonto.Api') -nologo -v q | Out-Null
if ($LASTEXITCODE -ne 0) { throw 'No compila la API.' }
dotnet build (Join-Path $raiz 'src\SistemaOdonto.Migrador') -nologo -v q | Out-Null
if ($LASTEXITCODE -ne 0) { throw 'No compila el migrador.' }

Write-Host "Creando $Base..."
dotnet run --project (Join-Path $raiz 'src\SistemaOdonto.Migrador') --no-build -- --cadena $cadena --crear-base
if ($LASTEXITCODE -ne 0) { throw 'Falló la creación de la base.' }

# El comando "usuario" de la API toma la base de la variable de entorno; se restaura al terminar.
$anterior = $env:ConnectionStrings__SistemaOdontologico
$entornoAnterior = $env:ASPNETCORE_ENVIRONMENT
$env:ConnectionStrings__SistemaOdontologico = $cadena
$env:ASPNETCORE_ENVIRONMENT = 'Development'
try {
    $usuarias = @(
        @{ Email = 'odontologa@ejemplo.com'; Nombre = 'Dra. Demo'; Rol = 'Odontologa' },
        @{ Email = 'recepcion@ejemplo.com'; Nombre = 'Recepción Demo'; Rol = 'Recepcionista' }
    )
    foreach ($u in $usuarias) {
        Write-Host ""
        Write-Host "Usuaria $($u.Email) ($($u.Rol))"
        $argumentos = @('run', '--project', (Join-Path $raiz 'src\SistemaOdonto.Api'), '--no-build', '--',
                        'usuario', '--email', $u.Email, '--nombre', $u.Nombre, '--rol', $u.Rol)
        if ($Clave) { @($Clave, $Clave) | & dotnet @argumentos } else { & dotnet @argumentos }
        if ($LASTEXITCODE -ne 0) { throw "No se pudo crear a $($u.Email)." }
    }
}
finally {
    $env:ConnectionStrings__SistemaOdontologico = $anterior
    $env:ASPNETCORE_ENVIRONMENT = $entornoAnterior
}

Write-Host ""
Write-Host 'Cargando datos ficticios...'
& sqlcmd @sql -d $Base -i (Join-Path $PSScriptRoot 'datos_demo.sql')
if ($LASTEXITCODE -ne 0) { throw 'Falló la carga de datos de demo.' }

Write-Host ""
Write-Host "Listo. Para abrir el sistema con esta base:  .\base-de-datos\demo\iniciar_demo.ps1 (o el ícono 'Abrir sistema')" -ForegroundColor Green
Write-Host "Ingresar como odontologa@ejemplo.com o recepcion@ejemplo.com con la contraseña que se eligió recién."
Write-Host "Ya se puede cerrar esta ventana."
