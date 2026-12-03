/*
  Migración 11: datos para el inicio de sesión
  --------------------------------------------
  El sistema va a estar en internet y guarda datos de salud, así que el acceso
  pide contraseña y un código de 6 dígitos de una app de autenticación (TOTP:
  Google Authenticator, Microsoft Authenticator, etc.).

  Columnas nuevas en Usuario:
    IntentosFallidos   errores seguidos (contraseña o código). Al llegar al
                       límite la cuenta se bloquea un rato y vuelve a 0.
    BloqueadoHasta     hasta cuándo está bloqueada la cuenta (NULL = no).
    SecretoTotp        clave de la app de autenticación, cifrada por la
                       aplicación (nunca en texto plano).
    TotpConfirmadoEn   cuándo la usuaria confirmó la app con un código válido.
                       Mientras sea NULL, después de la contraseña se le pide
                       configurarla.
    UltimoPasoTotp     último intervalo de 30 s cuyo código se aceptó: el mismo
                       código no se puede usar dos veces.
    SelloSeguridad     cambia al cambiar la contraseña o la app de
                       autenticación; las sesiones abiertas con el sello
                       anterior dejan de valer.

  Todo corre en una sola transacción: si algo falla, no se aplica nada.
*/
USE SistemaOdontologico;
GO
SET XACT_ABORT ON;
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
BEGIN TRANSACTION;
GO

ALTER TABLE Usuario ADD
    IntentosFallidos INT NOT NULL CONSTRAINT DF_Usuario_IntentosFallidos DEFAULT 0,
    BloqueadoHasta DATETIME2(0) NULL,
    SecretoTotp NVARCHAR(500) NULL,
    TotpConfirmadoEn DATETIME2(0) NULL,
    UltimoPasoTotp BIGINT NULL,
    SelloSeguridad UNIQUEIDENTIFIER NOT NULL CONSTRAINT DF_Usuario_SelloSeguridad DEFAULT NEWID();
GO

ALTER TABLE Usuario ADD
    CONSTRAINT CK_Usuario_IntentosFallidos CHECK (IntentosFallidos >= 0),
    -- No se puede dar por confirmada una app sin su clave.
    CONSTRAINT CK_Usuario_TotpConfirmado CHECK (TotpConfirmadoEn IS NULL OR SecretoTotp IS NOT NULL);
GO

COMMIT;
GO
