/*
  Da acceso a la aplicación con permisos mínimos (rol_aplicacion, migración 07)
  ------------------------------------------------------------------------------
  La instancia usa solo autenticación de Windows, así que la aplicación se
  conecta con la cuenta de Windows con la que corre (por ejemplo, la del
  servicio o la del usuario del consultorio). No hay contraseñas guardadas.

  Uso (una vez, en la PC del consultorio):
    sqlcmd -S ".\SQLEXPRESS" -E -C -i crear_usuario_aplicacion.sql -v Cuenta="PC-CONSULTORIO\Recepcion"

  Para un sitio en IIS sería algo como:  -v Cuenta="IIS APPPOOL\SistemaOdonto"
*/
USE SistemaOdontologico;
GO

IF SUSER_ID(N'$(Cuenta)') IS NULL
    CREATE LOGIN [$(Cuenta)] FROM WINDOWS WITH DEFAULT_DATABASE = SistemaOdontologico;

IF USER_ID(N'$(Cuenta)') IS NULL
    CREATE USER [$(Cuenta)] FOR LOGIN [$(Cuenta)];

ALTER ROLE rol_aplicacion ADD MEMBER [$(Cuenta)];
GO

PRINT N'Listo: $(Cuenta) entra a SistemaOdontologico con rol_aplicacion.';
GO
