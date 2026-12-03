/*
  Pruebas de permisos de la aplicación
  ------------------------------------
  Rol: rol_aplicacion (ver base-de-datos/07_migracion_rol_aplicacion.sql)

  Al empezar se crea un usuario de base de datos sin login (app_prueba) dentro
  de rol_aplicacion; cada prueba actúa como él con EXECUTE AS USER, dentro de
  una transacción que se deshace (ROLLBACK). Al terminar se borra el usuario.
  (No se crea dentro de cada transacción: el ROLLBACK lo borraría mientras
  todavía se está actuando como él.)

  Errores esperados:
    229  = permiso denegado sobre un objeto (SELECT/INSERT/UPDATE/DELETE)
    262  = permiso denegado para crear objetos
    1088 = no existe el objeto o no hay permiso (TRUNCATE, desactivar triggers)
    3701 = no se puede borrar el objeto (DROP)

  Requisito: que exista el usuario 1 con rol Odontologa. El paciente de prueba lo crea el script.
*/
USE SistemaOdontologico;
SET NOCOUNT ON;
SET QUOTED_IDENTIFIER ON;

DECLARE @R TABLE (
    Nro INT IDENTITY(1,1),
    Prueba NVARCHAR(200),
    Esperado NVARCHAR(100),
    Obtenido NVARCHAR(400),
    Resultado VARCHAR(5)
);
DECLARE @Prueba NVARCHAR(200), @Esperado NVARCHAR(100);
DECLARE @IdPac INT, @IdTurno INT, @IdDisp INT, @IdCargo INT, @IdPago INT;

EXEC sp_set_session_context 'IdUsuario', 1;

-- Paciente propio de las pruebas: así no se usa ningún paciente real
-- (con la migración 08, un paciente real con deuda vencida no puede recibir turnos).
DECLARE @P INT;
DELETE FROM Paciente WHERE DNI = 'PRUEBA-SUITE';  -- por si quedó de una corrida cortada
INSERT INTO Paciente (Nombre, Apellido, DNI) VALUES ('Paciente', 'Prueba', 'PRUEBA-SUITE');
SET @P = SCOPE_IDENTITY();

IF USER_ID('app_prueba') IS NOT NULL DROP USER app_prueba;  -- por si quedó de una corrida cortada
CREATE USER app_prueba WITHOUT LOGIN;
ALTER ROLE rol_aplicacion ADD MEMBER app_prueba;

------------------------------------------------------------------
-- Lo que la aplicación tiene que poder hacer
------------------------------------------------------------------
SET @Prueba = N'Leer pacientes y la vista de deudas';
SET @Esperado = N'Permitido';
BEGIN TRY
    BEGIN TRANSACTION;
    EXECUTE AS USER = 'app_prueba';

    SELECT @IdPac = COUNT(*) FROM Paciente;
    SELECT @IdPac = COUNT(*) FROM vw_AlertaDeuda;

    REVERT;
    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    IF USER_NAME() = N'app_prueba' REVERT;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Registrar un paciente y corregir sus datos';
SET @Esperado = N'Permitido';
BEGIN TRY
    BEGIN TRANSACTION;
    EXECUTE AS USER = 'app_prueba';

    INSERT INTO Paciente (Nombre, Apellido, DNI) VALUES ('Paciente', 'Prueba', 'PRUEBA-0002');
    SET @IdPac = SCOPE_IDENTITY();
    UPDATE Paciente SET Nombre = 'Paciente corregido' WHERE IdPaciente = @IdPac;

    REVERT;
    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    IF USER_NAME() = N'app_prueba' REVERT;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Dar un turno con usp_CrearTurno y cancelarlo (el historial lo escriben los triggers)';
SET @Esperado = N'Permitido';
BEGIN TRY
    BEGIN TRANSACTION;
    EXECUTE AS USER = 'app_prueba';

    INSERT INTO Disponibilidad (IdOdontologa, IdUsuarioCreador, FechaHoraInicio, FechaHoraFin)
    VALUES (1, 1, '2030-01-07 09:00', '2030-01-07 13:00');
    EXEC usp_CrearTurno @IdPaciente = @P, @IdOdontologa = 1,
         @FechaHoraInicio = '2030-01-07 10:00', @IdTurno = @IdTurno OUTPUT;
    UPDATE Turno SET EstadoTurno = 'Cancelado', MotivoCancelacion = N'Prueba' WHERE IdTurno = @IdTurno;

    IF (SELECT COUNT(*) FROM HistorialTurno WHERE IdTurno = @IdTurno) < 2
        THROW 50999, 'El historial no registro la creacion y la cancelacion.', 1;

    REVERT;
    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    IF USER_NAME() = N'app_prueba' REVERT;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Borrar una disponibilidad cargada';
SET @Esperado = N'Permitido';
BEGIN TRY
    BEGIN TRANSACTION;
    EXECUTE AS USER = 'app_prueba';

    INSERT INTO Disponibilidad (IdOdontologa, IdUsuarioCreador, FechaHoraInicio, FechaHoraFin)
    VALUES (1, 1, '2030-01-07 09:00', '2030-01-07 13:00');
    SET @IdDisp = SCOPE_IDENTITY();
    DELETE FROM Disponibilidad WHERE IdDisponibilidad = @IdDisp;

    REVERT;
    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    IF USER_NAME() = N'app_prueba' REVERT;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Cobrar, aplicar el pago y desaplicarlo';
SET @Esperado = N'Permitido';
BEGIN TRY
    BEGIN TRANSACTION;
    EXECUTE AS USER = 'app_prueba';

    INSERT INTO Cargo (IdPaciente, IdUsuarioCreador, Descripcion, Importe) VALUES (@P, 1, N'Control', 30000);
    SET @IdCargo = SCOPE_IDENTITY();
    INSERT INTO Pago (IdPaciente, IdUsuario, Importe, MetodoPago) VALUES (@P, 1, 10000, 'Efectivo');
    SET @IdPago = SCOPE_IDENTITY();
    INSERT INTO PagoCargo (IdPago, IdCargo, ImporteAplicado) VALUES (@IdPago, @IdCargo, 10000);
    DELETE FROM PagoCargo WHERE IdPago = @IdPago AND IdCargo = @IdCargo;

    REVERT;
    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    IF USER_NAME() = N'app_prueba' REVERT;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Registrar una acción en la auditoría';
SET @Esperado = N'Permitido';
BEGIN TRY
    BEGIN TRANSACTION;
    EXECUTE AS USER = 'app_prueba';

    INSERT INTO Auditoria (IdUsuario, FechaHora, TipoOperacion, Entidad, IdRegistro)
    VALUES (1, SYSDATETIME(), 'Prueba', 'Paciente', 1);

    REVERT;
    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    IF USER_NAME() = N'app_prueba' REVERT;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
-- Lo que la aplicación NO tiene que poder hacer
------------------------------------------------------------------
SET @Prueba = N'Borrar un paciente';
SET @Esperado = N'Error 229';
BEGIN TRY
    BEGIN TRANSACTION;
    EXECUTE AS USER = 'app_prueba';

    DELETE FROM Paciente WHERE IdPaciente = @P;

    REVERT;
    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    IF USER_NAME() = N'app_prueba' REVERT;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Borrar un cargo (se anula, no se borra)';
SET @Esperado = N'Error 229';
BEGIN TRY
    BEGIN TRANSACTION;
    EXECUTE AS USER = 'app_prueba';

    DELETE FROM Cargo WHERE IdPaciente = @P;

    REVERT;
    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    IF USER_NAME() = N'app_prueba' REVERT;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Escribir a mano en el historial de turnos';
SET @Esperado = N'Error 229';
BEGIN TRY
    BEGIN TRANSACTION;
    EXECUTE AS USER = 'app_prueba';

    UPDATE HistorialTurno SET IdUsuario = 1 WHERE 1 = 0;

    REVERT;
    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    IF USER_NAME() = N'app_prueba' REVERT;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Modificar un registro de la auditoría';
SET @Esperado = N'Error 229';
BEGIN TRY
    BEGIN TRANSACTION;
    EXECUTE AS USER = 'app_prueba';

    UPDATE Auditoria SET ValorNuevo = N'x' WHERE 1 = 0;

    REVERT;
    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    IF USER_NAME() = N'app_prueba' REVERT;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Desactivar los triggers de Turno';
SET @Esperado = N'Error 1088';
BEGIN TRY
    BEGIN TRANSACTION;
    EXECUTE AS USER = 'app_prueba';

    ALTER TABLE Turno DISABLE TRIGGER ALL;

    REVERT;
    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    IF USER_NAME() = N'app_prueba' REVERT;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Vaciar una tabla (TRUNCATE)';
SET @Esperado = N'Error 1088';
BEGIN TRY
    BEGIN TRANSACTION;
    EXECUTE AS USER = 'app_prueba';

    TRUNCATE TABLE Notificacion;

    REVERT;
    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    IF USER_NAME() = N'app_prueba' REVERT;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Borrar una tabla';
SET @Esperado = N'Error 3701';
BEGIN TRY
    BEGIN TRANSACTION;
    EXECUTE AS USER = 'app_prueba';

    DROP TABLE Notificacion;

    REVERT;
    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    IF USER_NAME() = N'app_prueba' REVERT;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Crear una tabla';
SET @Esperado = N'Error 262';
BEGIN TRY
    BEGIN TRANSACTION;
    EXECUTE AS USER = 'app_prueba';

    CREATE TABLE Intrusa (Id INT);

    REVERT;
    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    IF USER_NAME() = N'app_prueba' REVERT;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
EXEC sp_set_session_context 'IdUsuario', NULL;
DROP USER app_prueba;

DELETE FROM Paciente WHERE IdPaciente = @P;

SELECT Nro, Resultado, Prueba, Esperado, Obtenido FROM @R ORDER BY Nro;
