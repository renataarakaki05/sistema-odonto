/*
  Migración 03: integridad de cargos y pagos
  ------------------------------------------
  TR_PagoCargo_ValidarAplicacion controla las reglas de la aplicación de pagos,
  pero solo se dispara cuando cambia PagoCargo. Si después se modifica el Cargo
  o el Pago, las mismas reglas se podían romper sin que nadie lo viera:

    - anular un cargo que ya tiene pagos aplicados (la plata queda "perdida"),
    - bajar el importe de un cargo por debajo de lo ya pagado,
    - bajar el importe de un pago por debajo de lo ya aplicado,
    - pasar un cargo o un pago ya aplicado a otro paciente.

  Esta migración agrega un trigger en Cargo y otro en Pago que vuelven a
  controlar esas reglas. Se reutilizan los mismos números de error que
  PagoCargo cuando la regla es la misma:

    50001  El pago y el cargo deben pertenecer al mismo paciente.
    50002  Lo aplicado supera el importe del pago.
    50003  Lo aplicado supera el importe del cargo.
    50010  (nuevo) No se puede anular un cargo con pagos aplicados.

  Decisión: para anular un cargo pagado, primero hay que desaplicar sus pagos
  (borrar las filas de PagoCargo). Así la plata queda libre para aplicarse a
  otro cargo, y la anulación nunca esconde un pago.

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

------------------------------------------------------------------
-- 1. Cargo
------------------------------------------------------------------
CREATE TRIGGER TR_Cargo_ProtegerPagosAplicados
ON Cargo
AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    -- Lo único que puede romper una aplicación existente es cambiar
    -- el paciente, el importe o el estado del cargo.
    IF NOT (UPDATE(IdPaciente) OR UPDATE(Importe) OR UPDATE(Estado))
        RETURN;

    -- No se anula un cargo que tiene pagos aplicados.
    IF EXISTS (
        SELECT 1
        FROM inserted i
        WHERE i.Estado = 'Anulado'
          AND EXISTS (SELECT 1 FROM PagoCargo pc WHERE pc.IdCargo = i.IdCargo)
    )
    BEGIN
        THROW 50010,
            'No se puede anular un cargo con pagos aplicados. Desaplique los pagos primero.',
            1;
    END;

    -- El cargo y sus pagos siguen siendo del mismo paciente.
    IF EXISTS (
        SELECT 1
        FROM inserted i
        INNER JOIN PagoCargo pc ON pc.IdCargo = i.IdCargo
        INNER JOIN Pago p ON p.IdPago = pc.IdPago
        WHERE p.IdPaciente <> i.IdPaciente
    )
    BEGIN
        THROW 50001,
            'El pago y el cargo deben pertenecer al mismo paciente.',
            1;
    END;

    -- El cargo no puede quedar valiendo menos de lo que ya se pagó.
    IF EXISTS (
        SELECT 1
        FROM inserted i
        INNER JOIN (
            SELECT IdCargo, SUM(ImporteAplicado) AS TotalAplicado
            FROM PagoCargo
            GROUP BY IdCargo
        ) a ON a.IdCargo = i.IdCargo
        WHERE a.TotalAplicado > i.Importe
    )
    BEGIN
        THROW 50003,
            'El importe aplicado supera el importe del cargo.',
            1;
    END;
END;
GO

------------------------------------------------------------------
-- 2. Pago
------------------------------------------------------------------
CREATE TRIGGER TR_Pago_ProtegerAplicaciones
ON Pago
AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    IF NOT (UPDATE(IdPaciente) OR UPDATE(Importe))
        RETURN;

    -- El pago y los cargos a los que se aplicó siguen siendo del mismo paciente.
    IF EXISTS (
        SELECT 1
        FROM inserted i
        INNER JOIN PagoCargo pc ON pc.IdPago = i.IdPago
        INNER JOIN Cargo c ON c.IdCargo = pc.IdCargo
        WHERE c.IdPaciente <> i.IdPaciente
    )
    BEGIN
        THROW 50001,
            'El pago y el cargo deben pertenecer al mismo paciente.',
            1;
    END;

    -- El pago no puede quedar valiendo menos de lo que ya se aplicó.
    IF EXISTS (
        SELECT 1
        FROM inserted i
        INNER JOIN (
            SELECT IdPago, SUM(ImporteAplicado) AS TotalAplicado
            FROM PagoCargo
            GROUP BY IdPago
        ) a ON a.IdPago = i.IdPago
        WHERE a.TotalAplicado > i.Importe
    )
    BEGIN
        THROW 50002,
            'El importe aplicado supera el importe del pago.',
            1;
    END;
END;
GO

COMMIT TRANSACTION;
GO
