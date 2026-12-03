/*
  Migración 12: anular pagos y cargos con motivo
  ----------------------------------------------
  La aplicación no puede borrar pagos ni cargos (rol_aplicacion, migración 07).
  Un cargo cargado por error ya se podía anular; un pago, no. Ahora los dos se
  anulan indicando el motivo, y nada se borra: queda en la auditoría.

  Cambios:
    Pago.Estado            'Activo' (por defecto) o 'Anulado'.
    Pago.MotivoAnulacion   obligatorio si está anulado, vacío si no.
    Cargo.MotivoAnulacion  ídem para los cargos.

  Reglas nuevas:
    50020  no se aplica un pago anulado a ningún cargo.
    50021  no se anula un pago que está aplicado a cargos (primero se desaplica,
           igual que con los cargos: error 50010).
    50022  un pago anulado no se reactiva (se carga uno nuevo).

  Vistas: el saldo a favor (vw_DeudaPaciente) y las transferencias sin factura
  dejan de contar los pagos anulados.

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

ALTER TABLE Pago ADD
    Estado VARCHAR(20) NOT NULL CONSTRAINT DF_Pago_Estado DEFAULT 'Activo',
    MotivoAnulacion NVARCHAR(500) NULL;
GO

ALTER TABLE Cargo ADD MotivoAnulacion NVARCHAR(500) NULL;
GO

-- Los cargos anulados antes de esta migración no tenían motivo.
UPDATE Cargo SET MotivoAnulacion = N'Anulado antes de registrar motivos'
WHERE Estado = 'Anulado' AND MotivoAnulacion IS NULL;
GO

ALTER TABLE Pago ADD
    CONSTRAINT CK_Pago_Estado CHECK (Estado IN ('Activo', 'Anulado')),
    -- El IS NOT NULL hace falta: con NULL, LEN(...) > 0 da "desconocido" y un
    -- CHECK desconocido se acepta.
    CONSTRAINT CK_Pago_Anulacion CHECK (
        (Estado = 'Activo' AND MotivoAnulacion IS NULL)
        OR (Estado = 'Anulado' AND MotivoAnulacion IS NOT NULL AND LEN(LTRIM(RTRIM(MotivoAnulacion))) > 0));
GO

ALTER TABLE Cargo ADD
    CONSTRAINT CK_Cargo_Anulacion CHECK (
        (Estado = 'Activo' AND MotivoAnulacion IS NULL)
        OR (Estado = 'Anulado' AND MotivoAnulacion IS NOT NULL AND LEN(LTRIM(RTRIM(MotivoAnulacion))) > 0));
GO

ALTER TRIGGER TR_PagoCargo_ValidarAplicacion
ON PagoCargo
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    -- El pago y el cargo deben pertenecer al mismo paciente.
    IF EXISTS (
        SELECT 1
        FROM inserted i
        INNER JOIN Pago p ON p.IdPago = i.IdPago
        INNER JOIN Cargo c ON c.IdCargo = i.IdCargo
        WHERE p.IdPaciente <> c.IdPaciente
    )
    BEGIN
        THROW 50001,
            'El pago y el cargo deben pertenecer al mismo paciente.',
            1;
    END;

    -- No se permiten aplicaciones a cargos anulados.
    IF EXISTS (
        SELECT 1
        FROM inserted i
        INNER JOIN Cargo c ON c.IdCargo = i.IdCargo
        WHERE c.Estado = 'Anulado'
    )
    BEGIN
        THROW 50009,
            'No se puede aplicar un pago a un cargo anulado.',
            1;
    END;

    -- Ni de pagos anulados.
    IF EXISTS (
        SELECT 1
        FROM inserted i
        INNER JOIN Pago p ON p.IdPago = i.IdPago
        WHERE p.Estado = 'Anulado'
    )
    BEGIN
        THROW 50020,
            'No se puede aplicar un pago anulado.',
            1;
    END;

    -- Lo aplicado a un pago no puede superar lo recibido.
    IF EXISTS (
        SELECT 1
        FROM Pago p
        INNER JOIN (
            SELECT IdPago, SUM(ImporteAplicado) AS TotalAplicado
            FROM PagoCargo
            GROUP BY IdPago
        ) a ON a.IdPago = p.IdPago
        WHERE a.TotalAplicado > p.Importe
    )
    BEGIN
        THROW 50002,
            'El importe aplicado supera el importe del pago.',
            1;
    END;

    -- Lo aplicado a un cargo activo no puede superar su importe.
    IF EXISTS (
        SELECT 1
        FROM Cargo c
        INNER JOIN (
            SELECT IdCargo, SUM(ImporteAplicado) AS TotalAplicado
            FROM PagoCargo
            GROUP BY IdCargo
        ) a ON a.IdCargo = c.IdCargo
        WHERE a.TotalAplicado > c.Importe
          AND c.Estado = 'Activo'
    )
    BEGIN
        THROW 50003,
            'El importe aplicado supera el importe del cargo.',
            1;
    END;
END;
GO

ALTER TRIGGER TR_Pago_ProtegerAplicaciones
ON Pago
AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    IF NOT (UPDATE(IdPaciente) OR UPDATE(Importe) OR UPDATE(Estado))
        RETURN;

    -- No se anula un pago que está aplicado a cargos.
    IF EXISTS (
        SELECT 1
        FROM inserted i
        WHERE i.Estado = 'Anulado'
          AND EXISTS (SELECT 1 FROM PagoCargo pc WHERE pc.IdPago = i.IdPago)
    )
    BEGIN
        THROW 50021,
            'No se puede anular un pago aplicado a cargos. Desaplíquelo primero.',
            1;
    END;

    -- Un pago anulado no vuelve a estar activo.
    IF EXISTS (
        SELECT 1
        FROM inserted i
        INNER JOIN deleted d ON d.IdPago = i.IdPago
        WHERE d.Estado = 'Anulado' AND i.Estado = 'Activo'
    )
    BEGIN
        THROW 50022,
            'Un pago anulado no se reactiva. Cargue un pago nuevo.',
            1;
    END;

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

ALTER VIEW vw_DeudaPaciente
AS
WITH Deuda AS (
    SELECT
        IdPaciente,
        COUNT(*)            AS CargosImpagos,
        SUM(Saldo)          AS DeudaTotal,
        MIN(FechaCargo)     AS FechaCargoMasAntiguo,
        MAX(DiasDesdeCargo) AS DiasDeudaMasAntigua
    FROM vw_SaldoCargo
    WHERE Saldo > 0
    GROUP BY IdPaciente
),
SaldoAFavor AS (
    -- Plata que el paciente pagó y todavía no se aplicó a ningún cargo.
    SELECT
        p.IdPaciente,
        SUM(p.Importe - ISNULL(a.TotalAplicado, 0)) AS SaldoAFavor
    FROM Pago p
    LEFT JOIN (
        SELECT IdPago, SUM(ImporteAplicado) AS TotalAplicado
        FROM PagoCargo
        GROUP BY IdPago
    ) a ON a.IdPago = p.IdPago
    WHERE p.Estado = 'Activo'
    GROUP BY p.IdPaciente
),
UltimoContacto AS (
    SELECT IdPaciente, MAX(FechaHora) AS FechaUltimoContacto
    FROM ContactoDeuda
    GROUP BY IdPaciente
)
SELECT
    d.IdPaciente,
    pa.Apellido,
    pa.Nombre,
    pa.Telefono,
    pa.Email,
    d.CargosImpagos,
    d.DeudaTotal,
    ISNULL(f.SaldoAFavor, 0) AS SaldoAFavor,
    d.FechaCargoMasAntiguo,
    d.DiasDeudaMasAntigua,
    u.FechaUltimoContacto
FROM Deuda d
INNER JOIN Paciente pa ON pa.IdPaciente = d.IdPaciente
LEFT JOIN SaldoAFavor f ON f.IdPaciente = d.IdPaciente
LEFT JOIN UltimoContacto u ON u.IdPaciente = d.IdPaciente;
GO

ALTER VIEW vw_TransferenciaSinFactura
AS
SELECT
    pg.IdPago,
    pg.IdPaciente,
    pa.Apellido,
    pa.Nombre,
    pa.Email,               -- la factura se manda respondiendo el mail
    pg.FechaHoraPago,
    pg.Importe
FROM Pago pg
INNER JOIN Paciente pa ON pa.IdPaciente = pg.IdPaciente
WHERE pg.MetodoPago = 'Transferencia'
  AND pg.NumeroFactura IS NULL
  AND pg.Estado = 'Activo';
GO

COMMIT;
GO
