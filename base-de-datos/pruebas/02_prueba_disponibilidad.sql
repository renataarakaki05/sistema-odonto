/*
  Pruebas de disponibilidad
  -------------------------
  Trigger: TR_Disponibilidad_ProtegerTurnos

  Cada prueba corre dentro de una transacción que se deshace (ROLLBACK).
  Mismo formato que 01_prueba_turnos.sql.

  Ojo: hoy el trigger BLOQUEA los cambios que dejan turnos afuera. El documento
  de requisitos pide otra cosa: detectar los turnos afectados y avisar, sin
  reprogramarlos. Estas pruebas verifican lo que el trigger hace hoy.

  Requisito: que exista el usuario 1 con rol Odontologa y el paciente 1.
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
DECLARE @IdDisp INT, @IdTurno INT;

EXEC sp_set_session_context 'IdUsuario', 1;

------------------------------------------------------------------
SET @Prueba = N'Borrar una disponibilidad que tiene un turno reservado';
SET @Esperado = N'Error 50006';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Disponibilidad (IdOdontologa, IdUsuarioCreador, FechaHoraInicio, FechaHoraFin)
    VALUES (1, 1, '2030-01-07 09:00', '2030-01-07 13:00');
    SET @IdDisp = SCOPE_IDENTITY();

    INSERT INTO Turno (IdPaciente, IdOdontologa, FechaHoraInicio, FechaHoraFin)
    VALUES (1, 1, '2030-01-07 10:00', '2030-01-07 10:30');

    DELETE FROM Disponibilidad WHERE IdDisponibilidad = @IdDisp;

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Bloquear un horario que pisa un turno reservado';
SET @Esperado = N'Error 50006';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Disponibilidad (IdOdontologa, IdUsuarioCreador, FechaHoraInicio, FechaHoraFin)
    VALUES (1, 1, '2030-01-07 09:00', '2030-01-07 13:00');

    INSERT INTO Turno (IdPaciente, IdOdontologa, FechaHoraInicio, FechaHoraFin)
    VALUES (1, 1, '2030-01-07 10:00', '2030-01-07 10:30');

    INSERT INTO Disponibilidad (IdOdontologa, IdUsuarioCreador, FechaHoraInicio, FechaHoraFin, Estado)
    VALUES (1, 1, '2030-01-07 10:15', '2030-01-07 11:00', 'Bloqueada');

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Achicar una disponibilidad dejando afuera un turno';
SET @Esperado = N'Error 50006';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Disponibilidad (IdOdontologa, IdUsuarioCreador, FechaHoraInicio, FechaHoraFin)
    VALUES (1, 1, '2030-01-07 09:00', '2030-01-07 13:00');
    SET @IdDisp = SCOPE_IDENTITY();

    INSERT INTO Turno (IdPaciente, IdOdontologa, FechaHoraInicio, FechaHoraFin)
    VALUES (1, 1, '2030-01-07 12:00', '2030-01-07 12:30');

    UPDATE Disponibilidad SET FechaHoraFin = '2030-01-07 12:00' WHERE IdDisponibilidad = @IdDisp;

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Achicar una disponibilidad sin afectar turnos';
SET @Esperado = N'Permitido';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Disponibilidad (IdOdontologa, IdUsuarioCreador, FechaHoraInicio, FechaHoraFin)
    VALUES (1, 1, '2030-01-07 09:00', '2030-01-07 13:00');
    SET @IdDisp = SCOPE_IDENTITY();

    INSERT INTO Turno (IdPaciente, IdOdontologa, FechaHoraInicio, FechaHoraFin)
    VALUES (1, 1, '2030-01-07 10:00', '2030-01-07 10:30');

    UPDATE Disponibilidad SET FechaHoraFin = '2030-01-07 12:00' WHERE IdDisponibilidad = @IdDisp;

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Bloquear un horario libre';
SET @Esperado = N'Permitido';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Disponibilidad (IdOdontologa, IdUsuarioCreador, FechaHoraInicio, FechaHoraFin)
    VALUES (1, 1, '2030-01-07 09:00', '2030-01-07 13:00');

    INSERT INTO Turno (IdPaciente, IdOdontologa, FechaHoraInicio, FechaHoraFin)
    VALUES (1, 1, '2030-01-07 10:00', '2030-01-07 10:30');

    INSERT INTO Disponibilidad (IdOdontologa, IdUsuarioCreador, FechaHoraInicio, FechaHoraFin, Estado)
    VALUES (1, 1, '2030-01-07 11:00', '2030-01-07 12:00', 'Bloqueada');

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Borrar una disponibilidad cuyo único turno está cancelado';
SET @Esperado = N'Permitido';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Disponibilidad (IdOdontologa, IdUsuarioCreador, FechaHoraInicio, FechaHoraFin)
    VALUES (1, 1, '2030-01-07 09:00', '2030-01-07 13:00');
    SET @IdDisp = SCOPE_IDENTITY();

    INSERT INTO Turno (IdPaciente, IdOdontologa, FechaHoraInicio, FechaHoraFin)
    VALUES (1, 1, '2030-01-07 10:00', '2030-01-07 10:30');
    SET @IdTurno = SCOPE_IDENTITY();

    UPDATE Turno SET EstadoTurno = 'Cancelado', MotivoCancelacion = N'Prueba'
    WHERE IdTurno = @IdTurno;

    DELETE FROM Disponibilidad WHERE IdDisponibilidad = @IdDisp;

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
-- Hueco: la regla pide avisar y dejar el turno marcado, no bloquear.
------------------------------------------------------------------
SET @Prueba = N'[Hueco] Bloquear un horario con turno: se permite y el turno queda marcado en conflicto';
SET @Esperado = N'Permitido';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Disponibilidad (IdOdontologa, IdUsuarioCreador, FechaHoraInicio, FechaHoraFin)
    VALUES (1, 1, '2030-01-07 09:00', '2030-01-07 13:00');

    INSERT INTO Turno (IdPaciente, IdOdontologa, FechaHoraInicio, FechaHoraFin)
    VALUES (1, 1, '2030-01-07 10:00', '2030-01-07 10:30');
    SET @IdTurno = SCOPE_IDENTITY();

    INSERT INTO Disponibilidad (IdOdontologa, IdUsuarioCreador, FechaHoraInicio, FechaHoraFin, Estado)
    VALUES (1, 1, '2030-01-07 10:00', '2030-01-07 11:00', 'Bloqueada');

    IF NOT EXISTS (SELECT 1 FROM Turno WHERE IdTurno = @IdTurno AND TieneConflictoHorario = 1)
        THROW 50999, 'Se permitio el bloqueo, pero el turno no quedo marcado en conflicto.', 1;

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
