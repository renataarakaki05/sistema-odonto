/*
  Pruebas de anulación de pagos y cargos (migración 12)
  -----------------------------------------------------
  CHECK CK_Pago_Anulacion y CK_Cargo_Anulacion, triggers
  TR_PagoCargo_ValidarAplicacion (50020) y TR_Pago_ProtegerAplicaciones
  (50021, 50022), vistas vw_DeudaPaciente y vw_TransferenciaSinFactura.

  Cada prueba corre dentro de una transacción que se deshace (ROLLBACK).
  Mismo formato que 03_prueba_pagos.sql. Requisito: que exista el usuario 1.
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
DECLARE @IdCargo INT, @IdPago INT;

EXEC sp_set_session_context 'IdUsuario', 1;

DECLARE @P INT;
DELETE FROM Paciente WHERE DNI = 'PRUEBA-ANULAR';
INSERT INTO Paciente (Nombre, Apellido, DNI, Email) VALUES ('Paciente', 'Prueba', 'PRUEBA-ANULAR', 'prueba@ejemplo.com');
SET @P = SCOPE_IDENTITY();

------------------------------------------------------------------
SET @Prueba = N'Anular un pago sin motivo';
SET @Esperado = N'Error 547';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Pago (IdPaciente, IdUsuario, Importe, MetodoPago) VALUES (@P, 1, 10000, 'Efectivo');
    SET @IdPago = SCOPE_IDENTITY();
    UPDATE Pago SET Estado = 'Anulado' WHERE IdPago = @IdPago;

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Anular un pago sin aplicar, con motivo, queda en la auditoría';
SET @Esperado = N'Permitido';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Pago (IdPaciente, IdUsuario, Importe, MetodoPago) VALUES (@P, 1, 10000, 'Efectivo');
    SET @IdPago = SCOPE_IDENTITY();
    UPDATE Pago SET Estado = 'Anulado', MotivoAnulacion = N'Cargado dos veces' WHERE IdPago = @IdPago;

    IF NOT EXISTS (SELECT 1 FROM Auditoria
                   WHERE Entidad = 'Pago' AND IdRegistro = @IdPago AND TipoOperacion = 'Modificacion'
                     AND JSON_VALUE(ValorNuevo, '$.Estado') = 'Anulado'
                     AND JSON_VALUE(ValorNuevo, '$.MotivoAnulacion') = N'Cargado dos veces')
        THROW 50999, 'No quedo la anulacion en la auditoria.', 1;

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Anular un pago que está aplicado a un cargo';
SET @Esperado = N'Error 50021';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Cargo (IdPaciente, IdUsuarioCreador, Descripcion, Importe) VALUES (@P, 1, N'Cargo', 10000);
    SET @IdCargo = SCOPE_IDENTITY();
    INSERT INTO Pago (IdPaciente, IdUsuario, Importe, MetodoPago) VALUES (@P, 1, 10000, 'Efectivo');
    SET @IdPago = SCOPE_IDENTITY();
    INSERT INTO PagoCargo (IdPago, IdCargo, ImporteAplicado) VALUES (@IdPago, @IdCargo, 4000);

    UPDATE Pago SET Estado = 'Anulado', MotivoAnulacion = N'Error' WHERE IdPago = @IdPago;

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Desaplicar el pago y después anularlo: el cargo vuelve a deberse';
SET @Esperado = N'Permitido';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Cargo (IdPaciente, IdUsuarioCreador, Descripcion, Importe) VALUES (@P, 1, N'Cargo', 10000);
    SET @IdCargo = SCOPE_IDENTITY();
    INSERT INTO Pago (IdPaciente, IdUsuario, Importe, MetodoPago) VALUES (@P, 1, 10000, 'Efectivo');
    SET @IdPago = SCOPE_IDENTITY();
    INSERT INTO PagoCargo (IdPago, IdCargo, ImporteAplicado) VALUES (@IdPago, @IdCargo, 10000);

    DELETE FROM PagoCargo WHERE IdPago = @IdPago;
    UPDATE Pago SET Estado = 'Anulado', MotivoAnulacion = N'Error' WHERE IdPago = @IdPago;

    IF NOT EXISTS (SELECT 1 FROM vw_SaldoCargo WHERE IdCargo = @IdCargo AND Saldo = 10000)
        THROW 50999, 'El cargo no volvio a deberse completo.', 1;

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Aplicar un pago anulado a un cargo';
SET @Esperado = N'Error 50020';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Cargo (IdPaciente, IdUsuarioCreador, Descripcion, Importe) VALUES (@P, 1, N'Cargo', 10000);
    SET @IdCargo = SCOPE_IDENTITY();
    INSERT INTO Pago (IdPaciente, IdUsuario, Importe, MetodoPago, Estado, MotivoAnulacion)
    VALUES (@P, 1, 10000, 'Efectivo', 'Anulado', N'Error');
    SET @IdPago = SCOPE_IDENTITY();

    INSERT INTO PagoCargo (IdPago, IdCargo, ImporteAplicado) VALUES (@IdPago, @IdCargo, 10000);

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Reactivar un pago anulado';
SET @Esperado = N'Error 50022';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Pago (IdPaciente, IdUsuario, Importe, MetodoPago, Estado, MotivoAnulacion)
    VALUES (@P, 1, 10000, 'Efectivo', 'Anulado', N'Error');
    SET @IdPago = SCOPE_IDENTITY();

    UPDATE Pago SET Estado = 'Activo', MotivoAnulacion = NULL WHERE IdPago = @IdPago;

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Un pago anulado no suma saldo a favor ni figura sin factura';
SET @Esperado = N'Permitido';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Cargo (IdPaciente, IdUsuarioCreador, Descripcion, Importe) VALUES (@P, 1, N'Cargo', 30000);
    INSERT INTO Pago (IdPaciente, IdUsuario, Importe, MetodoPago) VALUES (@P, 1, 5000, 'Transferencia');
    INSERT INTO Pago (IdPaciente, IdUsuario, Importe, MetodoPago, Estado, MotivoAnulacion)
    VALUES (@P, 1, 10000, 'Transferencia', 'Anulado', N'Error');
    SET @IdPago = SCOPE_IDENTITY();

    IF NOT EXISTS (SELECT 1 FROM vw_DeudaPaciente WHERE IdPaciente = @P AND DeudaTotal = 30000 AND SaldoAFavor = 5000)
        THROW 50999, 'El saldo a favor cuenta el pago anulado.', 1;
    IF EXISTS (SELECT 1 FROM vw_TransferenciaSinFactura WHERE IdPago = @IdPago)
        THROW 50999, 'La transferencia anulada figura sin factura.', 1;

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Anular un cargo sin motivo';
SET @Esperado = N'Error 547';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Cargo (IdPaciente, IdUsuarioCreador, Descripcion, Importe) VALUES (@P, 1, N'Cargo', 10000);
    SET @IdCargo = SCOPE_IDENTITY();
    UPDATE Cargo SET Estado = 'Anulado' WHERE IdCargo = @IdCargo;

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Un cargo activo no lleva motivo de anulación';
SET @Esperado = N'Error 547';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Cargo (IdPaciente, IdUsuarioCreador, Descripcion, Importe, MotivoAnulacion)
    VALUES (@P, 1, N'Cargo', 10000, N'No corresponde');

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

DELETE FROM Paciente WHERE IdPaciente = @P;

SELECT Nro, Resultado, Prueba, Esperado, Obtenido FROM @R ORDER BY Nro;
