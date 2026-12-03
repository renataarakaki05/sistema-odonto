/*
  Pruebas de cargos y pagos
  -------------------------
  Triggers: TR_PagoCargo_ValidarAplicacion, TR_Cargo_ProtegerPagosAplicados,
            TR_Pago_ProtegerAplicaciones
  Restricciones CHECK y UNIQUE de Cargo, Pago y PagoCargo

  Cada prueba corre dentro de una transacción que se deshace (ROLLBACK).
  Mismo formato que 01_prueba_turnos.sql.

  Cada prueba crea sus propios cargos y pagos, así no depende de los datos
  de prueba que ya hay en la base.

  Requisito: que exista el usuario 1. El paciente de prueba lo crea el script.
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
DECLARE @IdCargo INT, @IdCargo2 INT, @IdPago INT, @IdPago2 INT, @IdPaciente2 INT;
DECLARE @Saldo DECIMAL(12,2);

-- Usuario que opera (lo exige la auditoría de cobros, migración 09)
EXEC sp_set_session_context 'IdUsuario', 1;

-- Paciente propio de las pruebas: así no se usa ningún paciente real
-- (con la migración 08, un paciente real con deuda vencida no puede recibir turnos).
DECLARE @P INT;
DELETE FROM Paciente WHERE DNI = 'PRUEBA-SUITE';  -- por si quedó de una corrida cortada
INSERT INTO Paciente (Nombre, Apellido, DNI) VALUES ('Paciente', 'Prueba', 'PRUEBA-SUITE');
SET @P = SCOPE_IDENTITY();

------------------------------------------------------------------
SET @Prueba = N'Pago parcial: el cargo queda con saldo pendiente';
SET @Esperado = N'Permitido';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Cargo (IdPaciente, IdUsuarioCreador, Descripcion, Importe)
    VALUES (@P, 1, N'Control de ortodoncia', 30000);
    SET @IdCargo = SCOPE_IDENTITY();

    INSERT INTO Pago (IdPaciente, IdUsuario, Importe, MetodoPago)
    VALUES (@P, 1, 10000, 'Efectivo');
    SET @IdPago = SCOPE_IDENTITY();

    INSERT INTO PagoCargo (IdPago, IdCargo, ImporteAplicado) VALUES (@IdPago, @IdCargo, 10000);

    SELECT @Saldo = c.Importe - ISNULL(SUM(pc.ImporteAplicado), 0)
    FROM Cargo c LEFT JOIN PagoCargo pc ON pc.IdCargo = c.IdCargo
    WHERE c.IdCargo = @IdCargo
    GROUP BY c.Importe;

    IF @Saldo <> 20000
        THROW 50999, 'El saldo del cargo no da 20000.', 1;

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Dos pagos parciales que completan el cargo';
SET @Esperado = N'Permitido';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Cargo (IdPaciente, IdUsuarioCreador, Descripcion, Importe)
    VALUES (@P, 1, N'Control de ortodoncia', 30000);
    SET @IdCargo = SCOPE_IDENTITY();

    INSERT INTO Pago (IdPaciente, IdUsuario, Importe, MetodoPago) VALUES (@P, 1, 10000, 'Efectivo');
    SET @IdPago = SCOPE_IDENTITY();
    INSERT INTO Pago (IdPaciente, IdUsuario, Importe, MetodoPago) VALUES (@P, 1, 20000, 'Transferencia');
    SET @IdPago2 = SCOPE_IDENTITY();

    INSERT INTO PagoCargo (IdPago, IdCargo, ImporteAplicado) VALUES (@IdPago, @IdCargo, 10000);
    INSERT INTO PagoCargo (IdPago, IdCargo, ImporteAplicado) VALUES (@IdPago2, @IdCargo, 20000);

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Un pago repartido entre dos cargos';
SET @Esperado = N'Permitido';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Cargo (IdPaciente, IdUsuarioCreador, Descripcion, Importe) VALUES (@P, 1, N'Cargo A', 5000);
    SET @IdCargo = SCOPE_IDENTITY();
    INSERT INTO Cargo (IdPaciente, IdUsuarioCreador, Descripcion, Importe) VALUES (@P, 1, N'Cargo B', 5000);
    SET @IdCargo2 = SCOPE_IDENTITY();

    INSERT INTO Pago (IdPaciente, IdUsuario, Importe, MetodoPago) VALUES (@P, 1, 10000, 'Efectivo');
    SET @IdPago = SCOPE_IDENTITY();

    INSERT INTO PagoCargo (IdPago, IdCargo, ImporteAplicado)
    VALUES (@IdPago, @IdCargo, 5000), (@IdPago, @IdCargo2, 5000);

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Aplicar el pago de un paciente al cargo de otro';
SET @Esperado = N'Error 50001';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Paciente (Nombre, Apellido, DNI) VALUES ('Paciente', 'Prueba', 'PRUEBA-0002');
    SET @IdPaciente2 = SCOPE_IDENTITY();

    INSERT INTO Cargo (IdPaciente, IdUsuarioCreador, Descripcion, Importe) VALUES (@P, 1, N'Cargo', 5000);
    SET @IdCargo = SCOPE_IDENTITY();
    INSERT INTO Pago (IdPaciente, IdUsuario, Importe, MetodoPago) VALUES (@IdPaciente2, 1, 5000, 'Efectivo');
    SET @IdPago = SCOPE_IDENTITY();

    INSERT INTO PagoCargo (IdPago, IdCargo, ImporteAplicado) VALUES (@IdPago, @IdCargo, 5000);

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Aplicar un pago a un cargo anulado';
SET @Esperado = N'Error 50009';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Cargo (IdPaciente, IdUsuarioCreador, Descripcion, Importe, Estado, MotivoAnulacion)
    VALUES (@P, 1, N'Cargo anulado', 5000, 'Anulado', N'Error de carga');
    SET @IdCargo = SCOPE_IDENTITY();
    INSERT INTO Pago (IdPaciente, IdUsuario, Importe, MetodoPago) VALUES (@P, 1, 5000, 'Efectivo');
    SET @IdPago = SCOPE_IDENTITY();

    INSERT INTO PagoCargo (IdPago, IdCargo, ImporteAplicado) VALUES (@IdPago, @IdCargo, 5000);

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Aplicar más plata de la que tiene el pago';
SET @Esperado = N'Error 50002';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Cargo (IdPaciente, IdUsuarioCreador, Descripcion, Importe) VALUES (@P, 1, N'Cargo', 30000);
    SET @IdCargo = SCOPE_IDENTITY();
    INSERT INTO Pago (IdPaciente, IdUsuario, Importe, MetodoPago) VALUES (@P, 1, 5000, 'Efectivo');
    SET @IdPago = SCOPE_IDENTITY();

    INSERT INTO PagoCargo (IdPago, IdCargo, ImporteAplicado) VALUES (@IdPago, @IdCargo, 8000);

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Aplicar a un cargo más de lo que vale';
SET @Esperado = N'Error 50003';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Cargo (IdPaciente, IdUsuarioCreador, Descripcion, Importe) VALUES (@P, 1, N'Cargo', 1000);
    SET @IdCargo = SCOPE_IDENTITY();
    INSERT INTO Pago (IdPaciente, IdUsuario, Importe, MetodoPago) VALUES (@P, 1, 5000, 'Efectivo');
    SET @IdPago = SCOPE_IDENTITY();

    INSERT INTO PagoCargo (IdPago, IdCargo, ImporteAplicado) VALUES (@IdPago, @IdCargo, 1500);

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Aplicar dos veces el mismo pago al mismo cargo';
SET @Esperado = N'Error 2627';  -- 2627 = violación de UNIQUE (UQ_PagoCargo)
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Cargo (IdPaciente, IdUsuarioCreador, Descripcion, Importe) VALUES (@P, 1, N'Cargo', 10000);
    SET @IdCargo = SCOPE_IDENTITY();
    INSERT INTO Pago (IdPaciente, IdUsuario, Importe, MetodoPago) VALUES (@P, 1, 10000, 'Efectivo');
    SET @IdPago = SCOPE_IDENTITY();

    INSERT INTO PagoCargo (IdPago, IdCargo, ImporteAplicado) VALUES (@IdPago, @IdCargo, 2000);
    INSERT INTO PagoCargo (IdPago, IdCargo, ImporteAplicado) VALUES (@IdPago, @IdCargo, 3000);

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Pago con importe cero';
SET @Esperado = N'Error 547';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Pago (IdPaciente, IdUsuario, Importe, MetodoPago) VALUES (@P, 1, 0, 'Efectivo');

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
-- Cambios en Cargo y Pago después de aplicar pagos
-- (TR_Cargo_ProtegerPagosAplicados y TR_Pago_ProtegerAplicaciones,
--  migración 03)
------------------------------------------------------------------
SET @Prueba = N'Anular un cargo que ya tiene pagos aplicados';
SET @Esperado = N'Error 50010';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Cargo (IdPaciente, IdUsuarioCreador, Descripcion, Importe) VALUES (@P, 1, N'Cargo', 10000);
    SET @IdCargo = SCOPE_IDENTITY();
    INSERT INTO Pago (IdPaciente, IdUsuario, Importe, MetodoPago) VALUES (@P, 1, 10000, 'Efectivo');
    SET @IdPago = SCOPE_IDENTITY();
    INSERT INTO PagoCargo (IdPago, IdCargo, ImporteAplicado) VALUES (@IdPago, @IdCargo, 10000);

    UPDATE Cargo SET Estado = 'Anulado', MotivoAnulacion = N'Error de carga' WHERE IdCargo = @IdCargo;

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Desaplicar el pago y después anular el cargo (la plata queda libre)';
SET @Esperado = N'Permitido';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Cargo (IdPaciente, IdUsuarioCreador, Descripcion, Importe) VALUES (@P, 1, N'Cargo', 10000);
    SET @IdCargo = SCOPE_IDENTITY();
    INSERT INTO Cargo (IdPaciente, IdUsuarioCreador, Descripcion, Importe) VALUES (@P, 1, N'Cargo correcto', 10000);
    SET @IdCargo2 = SCOPE_IDENTITY();
    INSERT INTO Pago (IdPaciente, IdUsuario, Importe, MetodoPago) VALUES (@P, 1, 10000, 'Efectivo');
    SET @IdPago = SCOPE_IDENTITY();
    INSERT INTO PagoCargo (IdPago, IdCargo, ImporteAplicado) VALUES (@IdPago, @IdCargo, 10000);

    DELETE FROM PagoCargo WHERE IdPago = @IdPago AND IdCargo = @IdCargo;
    UPDATE Cargo SET Estado = 'Anulado', MotivoAnulacion = N'Error de carga' WHERE IdCargo = @IdCargo;

    -- El mismo pago se aplica al cargo correcto.
    INSERT INTO PagoCargo (IdPago, IdCargo, ImporteAplicado) VALUES (@IdPago, @IdCargo2, 10000);

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Bajar el importe de un pago por debajo de lo ya aplicado';
SET @Esperado = N'Error 50002';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Cargo (IdPaciente, IdUsuarioCreador, Descripcion, Importe) VALUES (@P, 1, N'Cargo', 10000);
    SET @IdCargo = SCOPE_IDENTITY();
    INSERT INTO Pago (IdPaciente, IdUsuario, Importe, MetodoPago) VALUES (@P, 1, 10000, 'Efectivo');
    SET @IdPago = SCOPE_IDENTITY();
    INSERT INTO PagoCargo (IdPago, IdCargo, ImporteAplicado) VALUES (@IdPago, @IdCargo, 10000);

    UPDATE Pago SET Importe = 1000 WHERE IdPago = @IdPago;

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Corregir el importe de un pago sin bajar de lo aplicado';
SET @Esperado = N'Permitido';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Cargo (IdPaciente, IdUsuarioCreador, Descripcion, Importe) VALUES (@P, 1, N'Cargo', 10000);
    SET @IdCargo = SCOPE_IDENTITY();
    INSERT INTO Pago (IdPaciente, IdUsuario, Importe, MetodoPago) VALUES (@P, 1, 10000, 'Efectivo');
    SET @IdPago = SCOPE_IDENTITY();
    INSERT INTO PagoCargo (IdPago, IdCargo, ImporteAplicado) VALUES (@IdPago, @IdCargo, 6000);

    UPDATE Pago SET Importe = 6000 WHERE IdPago = @IdPago;   -- justo lo aplicado
    UPDATE Pago SET Importe = 12000 WHERE IdPago = @IdPago;  -- subir siempre se puede

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Bajar el importe de un cargo por debajo de lo ya pagado';
SET @Esperado = N'Error 50003';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Cargo (IdPaciente, IdUsuarioCreador, Descripcion, Importe) VALUES (@P, 1, N'Cargo', 10000);
    SET @IdCargo = SCOPE_IDENTITY();
    INSERT INTO Pago (IdPaciente, IdUsuario, Importe, MetodoPago) VALUES (@P, 1, 10000, 'Efectivo');
    SET @IdPago = SCOPE_IDENTITY();
    INSERT INTO PagoCargo (IdPago, IdCargo, ImporteAplicado) VALUES (@IdPago, @IdCargo, 10000);

    UPDATE Cargo SET Importe = 1000 WHERE IdCargo = @IdCargo;

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Corregir el importe de un cargo sin bajar de lo pagado';
SET @Esperado = N'Permitido';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Cargo (IdPaciente, IdUsuarioCreador, Descripcion, Importe) VALUES (@P, 1, N'Cargo', 10000);
    SET @IdCargo = SCOPE_IDENTITY();
    INSERT INTO Pago (IdPaciente, IdUsuario, Importe, MetodoPago) VALUES (@P, 1, 4000, 'Efectivo');
    SET @IdPago = SCOPE_IDENTITY();
    INSERT INTO PagoCargo (IdPago, IdCargo, ImporteAplicado) VALUES (@IdPago, @IdCargo, 4000);

    UPDATE Cargo SET Importe = 8000 WHERE IdCargo = @IdCargo;

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Pasar un pago ya aplicado a otro paciente';
SET @Esperado = N'Error 50001';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Paciente (Nombre, Apellido, DNI) VALUES ('Paciente', 'Prueba', 'PRUEBA-0002');
    SET @IdPaciente2 = SCOPE_IDENTITY();

    INSERT INTO Cargo (IdPaciente, IdUsuarioCreador, Descripcion, Importe) VALUES (@P, 1, N'Cargo', 10000);
    SET @IdCargo = SCOPE_IDENTITY();
    INSERT INTO Pago (IdPaciente, IdUsuario, Importe, MetodoPago) VALUES (@P, 1, 10000, 'Efectivo');
    SET @IdPago = SCOPE_IDENTITY();
    INSERT INTO PagoCargo (IdPago, IdCargo, ImporteAplicado) VALUES (@IdPago, @IdCargo, 10000);

    UPDATE Pago SET IdPaciente = @IdPaciente2 WHERE IdPago = @IdPago;

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Pasar un cargo ya pagado a otro paciente';
SET @Esperado = N'Error 50001';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Paciente (Nombre, Apellido, DNI) VALUES ('Paciente', 'Prueba', 'PRUEBA-0002');
    SET @IdPaciente2 = SCOPE_IDENTITY();

    INSERT INTO Cargo (IdPaciente, IdUsuarioCreador, Descripcion, Importe) VALUES (@P, 1, N'Cargo', 10000);
    SET @IdCargo = SCOPE_IDENTITY();
    INSERT INTO Pago (IdPaciente, IdUsuario, Importe, MetodoPago) VALUES (@P, 1, 10000, 'Efectivo');
    SET @IdPago = SCOPE_IDENTITY();
    INSERT INTO PagoCargo (IdPago, IdCargo, ImporteAplicado) VALUES (@IdPago, @IdCargo, 10000);

    UPDATE Cargo SET IdPaciente = @IdPaciente2 WHERE IdCargo = @IdCargo;

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Corregir el paciente de un pago que todavía no se aplicó';
SET @Esperado = N'Permitido';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Paciente (Nombre, Apellido, DNI) VALUES ('Paciente', 'Prueba', 'PRUEBA-0002');
    SET @IdPaciente2 = SCOPE_IDENTITY();

    INSERT INTO Pago (IdPaciente, IdUsuario, Importe, MetodoPago) VALUES (@P, 1, 10000, 'Efectivo');
    SET @IdPago = SCOPE_IDENTITY();

    UPDATE Pago SET IdPaciente = @IdPaciente2 WHERE IdPago = @IdPago;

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
