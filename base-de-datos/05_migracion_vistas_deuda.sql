/*
  Migración 05: saldos y alertas de deuda
  ---------------------------------------
  Regla de negocio: calcular y consultar los saldos pendientes por paciente, y
  generar una alerta interna cuando una deuda tiene más de 3 días.

  Por qué vistas y no una tabla de alertas:
    - SQL Server Express no ejecuta trabajos programados (no tiene SQL Agent),
      así que la base no puede "despertarse" sola al cuarto día para crear
      una alerta.
    - Un saldo guardado en una columna se puede desactualizar; una vista lo
      calcula siempre a partir de Cargo y PagoCargo, que son la fuente de verdad.
  La aplicación consulta vw_AlertaDeuda al abrir (o cuando recepción entra a
  cobros), y la alerta está siempre al día.

  Vistas:
    vw_SaldoCargo     Un registro por cargo activo: importe, lo pagado y el saldo.
    vw_DeudaPaciente  Un registro por paciente con deuda: total, cargo más
                      antiguo, saldo a favor (pagos sin aplicar) y último contacto.
    vw_AlertaDeuda    Los pacientes de vw_DeudaPaciente cuya deuda más antigua
                      tiene más de 3 días.

  Los cargos anulados no generan deuda. Los días se cuentan por fecha de
  calendario: un cargo del lunes tiene 4 días de antigüedad el viernes.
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
-- Saldo de cada cargo activo
------------------------------------------------------------------
CREATE VIEW vw_SaldoCargo
AS
SELECT
    c.IdCargo,
    c.IdPaciente,
    c.IdConsulta,
    c.Descripcion,
    c.FechaCargo,
    c.Importe,
    ISNULL(a.TotalPagado, 0)             AS TotalPagado,
    c.Importe - ISNULL(a.TotalPagado, 0) AS Saldo,
    DATEDIFF(DAY, CAST(c.FechaCargo AS DATE), CAST(SYSDATETIME() AS DATE)) AS DiasDesdeCargo
FROM Cargo c
LEFT JOIN (
    SELECT IdCargo, SUM(ImporteAplicado) AS TotalPagado
    FROM PagoCargo
    GROUP BY IdCargo
) a ON a.IdCargo = c.IdCargo
WHERE c.Estado = 'Activo';
GO

------------------------------------------------------------------
-- Deuda de cada paciente
------------------------------------------------------------------
CREATE VIEW vw_DeudaPaciente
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

------------------------------------------------------------------
-- Alerta: deudas con más de 3 días
------------------------------------------------------------------
CREATE VIEW vw_AlertaDeuda
AS
SELECT
    d.IdPaciente,
    d.Apellido,
    d.Nombre,
    d.Telefono,
    d.Email,
    d.CargosImpagos,
    d.DeudaTotal,
    d.SaldoAFavor,
    d.FechaCargoMasAntiguo,
    d.DiasDeudaMasAntigua,
    d.FechaUltimoContacto,
    -- Parte de la deuda que ya pasó los 3 días (puede haber cargos más nuevos).
    (
        SELECT SUM(s.Saldo)
        FROM vw_SaldoCargo s
        WHERE s.IdPaciente = d.IdPaciente
          AND s.Saldo > 0
          AND s.DiasDesdeCargo > 3
    ) AS DeudaVencida
FROM vw_DeudaPaciente d
WHERE d.DiasDeudaMasAntigua > 3;
GO

COMMIT TRANSACTION;
GO
