/*
  Pruebas de saldos y alertas de deuda
  ------------------------------------
  Vistas: vw_SaldoCargo, vw_DeudaPaciente, vw_AlertaDeuda
  (ver base-de-datos/05_migracion_vistas_deuda.sql)

  Cada prueba crea su propio paciente, así no se mezcla con los datos que ya
  hay en la base, y corre dentro de una transacción que se deshace (ROLLBACK).
  Mismo formato que 01_prueba_turnos.sql.

  Las fechas de los cargos se calculan desde hoy ("hace 4 días"), así las
  pruebas dan lo mismo cualquier día que se corran.

  Requisito: que exista el usuario 1.
*/
USE SistemaOdontologico;
SET NOCOUNT ON;

DECLARE @R TABLE (
    Nro INT IDENTITY(1,1),
    Prueba NVARCHAR(200),
    Esperado NVARCHAR(100),
    Obtenido NVARCHAR(400),
    Resultado VARCHAR(5)
);
DECLARE @Prueba NVARCHAR(200), @Esperado NVARCHAR(100);
DECLARE @IdPac INT, @IdCargo INT, @IdCargo2 INT, @IdPago INT;
DECLARE @Hoy DATETIME2 = CAST(CAST(SYSDATETIME() AS DATE) AS DATETIME2);

-- Usuario que opera (lo exige la auditoría de cobros, migración 09)
EXEC sp_set_session_context 'IdUsuario', 1;

------------------------------------------------------------------
SET @Prueba = N'Cargo sin pagos: el saldo es el importe completo';
SET @Esperado = N'Permitido';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Paciente (Nombre, Apellido, DNI) VALUES ('Paciente', 'Deuda', 'PRUEBA-DEUDA');
    SET @IdPac = SCOPE_IDENTITY();
    INSERT INTO Cargo (IdPaciente, IdUsuarioCreador, Descripcion, Importe, FechaCargo)
    VALUES (@IdPac, 1, N'Control', 30000, @Hoy);
    SET @IdCargo = SCOPE_IDENTITY();

    IF NOT EXISTS (SELECT 1 FROM vw_SaldoCargo
                   WHERE IdCargo = @IdCargo AND TotalPagado = 0 AND Saldo = 30000)
        THROW 50999, 'vw_SaldoCargo no muestra saldo 30000.', 1;
    IF NOT EXISTS (SELECT 1 FROM vw_DeudaPaciente
                   WHERE IdPaciente = @IdPac AND DeudaTotal = 30000 AND CargosImpagos = 1)
        THROW 50999, 'vw_DeudaPaciente no muestra deuda 30000.', 1;

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Pago parcial: el saldo baja a lo que falta pagar';
SET @Esperado = N'Permitido';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Paciente (Nombre, Apellido, DNI) VALUES ('Paciente', 'Deuda', 'PRUEBA-DEUDA');
    SET @IdPac = SCOPE_IDENTITY();
    INSERT INTO Cargo (IdPaciente, IdUsuarioCreador, Descripcion, Importe, FechaCargo)
    VALUES (@IdPac, 1, N'Control', 30000, @Hoy);
    SET @IdCargo = SCOPE_IDENTITY();
    INSERT INTO Pago (IdPaciente, IdUsuario, Importe, MetodoPago) VALUES (@IdPac, 1, 10000, 'Efectivo');
    SET @IdPago = SCOPE_IDENTITY();
    INSERT INTO PagoCargo (IdPago, IdCargo, ImporteAplicado) VALUES (@IdPago, @IdCargo, 10000);

    IF NOT EXISTS (SELECT 1 FROM vw_SaldoCargo
                   WHERE IdCargo = @IdCargo AND TotalPagado = 10000 AND Saldo = 20000)
        THROW 50999, 'vw_SaldoCargo no muestra saldo 20000.', 1;
    IF NOT EXISTS (SELECT 1 FROM vw_DeudaPaciente WHERE IdPaciente = @IdPac AND DeudaTotal = 20000)
        THROW 50999, 'vw_DeudaPaciente no muestra deuda 20000.', 1;

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Cargo pagado por completo: el paciente no figura como deudor';
SET @Esperado = N'Permitido';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Paciente (Nombre, Apellido, DNI) VALUES ('Paciente', 'Deuda', 'PRUEBA-DEUDA');
    SET @IdPac = SCOPE_IDENTITY();
    INSERT INTO Cargo (IdPaciente, IdUsuarioCreador, Descripcion, Importe, FechaCargo)
    VALUES (@IdPac, 1, N'Control', 30000, DATEADD(DAY, -10, @Hoy));
    SET @IdCargo = SCOPE_IDENTITY();
    INSERT INTO Pago (IdPaciente, IdUsuario, Importe, MetodoPago) VALUES (@IdPac, 1, 30000, 'Transferencia');
    SET @IdPago = SCOPE_IDENTITY();
    INSERT INTO PagoCargo (IdPago, IdCargo, ImporteAplicado) VALUES (@IdPago, @IdCargo, 30000);

    IF EXISTS (SELECT 1 FROM vw_DeudaPaciente WHERE IdPaciente = @IdPac)
        THROW 50999, 'Un paciente sin deuda figura en vw_DeudaPaciente.', 1;
    IF EXISTS (SELECT 1 FROM vw_AlertaDeuda WHERE IdPaciente = @IdPac)
        THROW 50999, 'Un paciente sin deuda figura en vw_AlertaDeuda.', 1;

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Un cargo anulado no genera deuda';
SET @Esperado = N'Permitido';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Paciente (Nombre, Apellido, DNI) VALUES ('Paciente', 'Deuda', 'PRUEBA-DEUDA');
    SET @IdPac = SCOPE_IDENTITY();
    INSERT INTO Cargo (IdPaciente, IdUsuarioCreador, Descripcion, Importe, FechaCargo, Estado, MotivoAnulacion)
    VALUES (@IdPac, 1, N'Cargado por error', 30000, DATEADD(DAY, -10, @Hoy), 'Anulado', N'Error de carga');

    IF EXISTS (SELECT 1 FROM vw_SaldoCargo WHERE IdPaciente = @IdPac)
        THROW 50999, 'El cargo anulado aparece en vw_SaldoCargo.', 1;
    IF EXISTS (SELECT 1 FROM vw_DeudaPaciente WHERE IdPaciente = @IdPac)
        THROW 50999, 'El cargo anulado genera deuda.', 1;

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Deuda de hace 3 días: todavía no hay alerta';
SET @Esperado = N'Permitido';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Paciente (Nombre, Apellido, DNI) VALUES ('Paciente', 'Deuda', 'PRUEBA-DEUDA');
    SET @IdPac = SCOPE_IDENTITY();
    INSERT INTO Cargo (IdPaciente, IdUsuarioCreador, Descripcion, Importe, FechaCargo)
    VALUES (@IdPac, 1, N'Control', 30000, DATEADD(DAY, -3, @Hoy));

    IF NOT EXISTS (SELECT 1 FROM vw_DeudaPaciente WHERE IdPaciente = @IdPac AND DiasDeudaMasAntigua = 3)
        THROW 50999, 'La deuda no figura con 3 dias.', 1;
    IF EXISTS (SELECT 1 FROM vw_AlertaDeuda WHERE IdPaciente = @IdPac)
        THROW 50999, 'Hay alerta con solo 3 dias de deuda.', 1;

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Deuda de hace 4 días: aparece la alerta';
SET @Esperado = N'Permitido';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Paciente (Nombre, Apellido, DNI) VALUES ('Paciente', 'Deuda', 'PRUEBA-DEUDA');
    SET @IdPac = SCOPE_IDENTITY();
    INSERT INTO Cargo (IdPaciente, IdUsuarioCreador, Descripcion, Importe, FechaCargo)
    VALUES (@IdPac, 1, N'Control', 30000, DATEADD(DAY, -4, @Hoy));

    IF NOT EXISTS (SELECT 1 FROM vw_AlertaDeuda
                   WHERE IdPaciente = @IdPac AND DeudaVencida = 30000 AND DiasDeudaMasAntigua = 4)
        THROW 50999, 'No aparece la alerta con 4 dias de deuda.', 1;

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Dos cargos (uno viejo y uno de hoy): total y parte vencida por separado';
SET @Esperado = N'Permitido';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Paciente (Nombre, Apellido, DNI) VALUES ('Paciente', 'Deuda', 'PRUEBA-DEUDA');
    SET @IdPac = SCOPE_IDENTITY();
    INSERT INTO Cargo (IdPaciente, IdUsuarioCreador, Descripcion, Importe, FechaCargo)
    VALUES (@IdPac, 1, N'Control de hace 10 dias', 30000, DATEADD(DAY, -10, @Hoy)),
           (@IdPac, 1, N'Control de hoy', 25000, @Hoy);

    IF NOT EXISTS (SELECT 1 FROM vw_AlertaDeuda
                   WHERE IdPaciente = @IdPac
                     AND CargosImpagos = 2
                     AND DeudaTotal = 55000
                     AND DeudaVencida = 30000
                     AND DiasDeudaMasAntigua = 10)
        THROW 50999, 'Los totales de la alerta no son 55000 / 30000 / 10 dias.', 1;

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Pago sin aplicar: se muestra como saldo a favor, no baja la deuda';
SET @Esperado = N'Permitido';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Paciente (Nombre, Apellido, DNI) VALUES ('Paciente', 'Deuda', 'PRUEBA-DEUDA');
    SET @IdPac = SCOPE_IDENTITY();
    INSERT INTO Cargo (IdPaciente, IdUsuarioCreador, Descripcion, Importe, FechaCargo)
    VALUES (@IdPac, 1, N'Control', 30000, @Hoy);
    INSERT INTO Pago (IdPaciente, IdUsuario, Importe, MetodoPago) VALUES (@IdPac, 1, 12000, 'Transferencia');

    IF NOT EXISTS (SELECT 1 FROM vw_DeudaPaciente
                   WHERE IdPaciente = @IdPac AND DeudaTotal = 30000 AND SaldoAFavor = 12000)
        THROW 50999, 'No se ve deuda 30000 con saldo a favor 12000.', 1;

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'La alerta muestra la fecha del último contacto por la deuda';
SET @Esperado = N'Permitido';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Paciente (Nombre, Apellido, DNI) VALUES ('Paciente', 'Deuda', 'PRUEBA-DEUDA');
    SET @IdPac = SCOPE_IDENTITY();
    INSERT INTO Cargo (IdPaciente, IdUsuarioCreador, Descripcion, Importe, FechaCargo)
    VALUES (@IdPac, 1, N'Control', 30000, DATEADD(DAY, -10, @Hoy));

    INSERT INTO ContactoDeuda (IdPaciente, IdUsuario, FechaHora, MedioContacto, Resultado)
    VALUES (@IdPac, 1, DATEADD(DAY, -5, @Hoy), 'Telefono', N'No atendio'),
           (@IdPac, 1, DATEADD(DAY, -2, @Hoy), 'Email', N'Dijo que paga el viernes');

    IF NOT EXISTS (SELECT 1 FROM vw_AlertaDeuda
                   WHERE IdPaciente = @IdPac AND FechaUltimoContacto = DATEADD(DAY, -2, @Hoy))
        THROW 50999, 'La alerta no muestra el contacto mas reciente.', 1;

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
EXEC sp_set_session_context 'IdUsuario', NULL;

SELECT Nro, Resultado, Prueba, Esperado, Obtenido FROM @R ORDER BY Nro;
