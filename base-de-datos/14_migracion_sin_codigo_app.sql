/*
  Migración 14: ingreso solo con usuario y contraseña
  ---------------------------------------------------
  Decisión del cliente (2026-12-03): no quiere el código de la app de
  autenticación. Se quitan las columnas que guardaban esa configuración (la
  clave cifrada, cuándo se confirmó y el último código usado).

  Siguen: IntentosFallidos y BloqueadoHasta (bloqueo por contraseñas mal
  puestas) y SelloSeguridad (cambiar la contraseña cierra las sesiones).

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

ALTER TABLE Usuario DROP CONSTRAINT CK_Usuario_TotpConfirmado;
GO

ALTER TABLE Usuario DROP COLUMN SecretoTotp, TotpConfirmadoEn, UltimoPasoTotp;
GO

COMMIT;
GO
