/*
  Pruebas de disponibilidad y conflictos de horario
  -------------------------------------------------
  Triggers: TR_Disponibilidad_DetectarConflictos, TR_Turno_NotificarConflicto,
            TR_Turno_ValidarDisponibilidad, TR_Turno_RegistrarHistorial
  (ver base-de-datos/02_migracion_conflictos_disponibilidad.sql)

  Regla: un cambio de disponibilidad que deja turnos afuera se acepta, marca
  los turnos (TieneConflictoHorario = 1) y avisa a recepción. Nunca reprograma.

  Cada prueba corre dentro de una transacción que se deshace (ROLLBACK).
  Mismo formato que 01_prueba_turnos.sql.

  Requisito: que exista el usuario 1 con rol Odontologa (el paciente de prueba lo crea el script)
  y la consulta 1.
*/
USE SistemaOdontologico;
SET NOCOUNT ON;
SET QUOTED_IDENTIFIER ON;  -- lo exige el índice filtrado de Notificacion

DECLARE @R TABLE (
    Nro INT IDENTITY(1,1),
    Prueba NVARCHAR(200),
    Esperado NVARCHAR(100),
    Obtenido NVARCHAR(400),
    Resultado VARCHAR(5)
);
DECLARE @Prueba NVARCHAR(200), @Esperado NVARCHAR(100);
DECLARE @IdDisp INT, @IdBloqueo INT, @IdTurno INT, @IdTurno2 INT;

EXEC sp_set_session_context 'IdUsuario', 1;

-- Paciente propio de las pruebas: así no se usa ningún paciente real
-- (con la migración 08, un paciente real con deuda vencida no puede recibir turnos).
DECLARE @P INT;
DELETE FROM Paciente WHERE DNI = 'PRUEBA-SUITE';  -- por si quedó de una corrida cortada
INSERT INTO Paciente (Nombre, Apellido, DNI) VALUES ('Paciente', 'Prueba', 'PRUEBA-SUITE');
SET @P = SCOPE_IDENTITY();

-- Todas las pruebas usan una fecha futura sin datos reales:
-- disponibilidad del lunes 7/1/2030 de 09:00 a 13:00.

------------------------------------------------------------------
SET @Prueba = N'Bloquear un horario con dos turnos: se acepta, se marcan y se avisa a recepción';
SET @Esperado = N'Permitido';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Disponibilidad (IdOdontologa, IdUsuarioCreador, FechaHoraInicio, FechaHoraFin)
    VALUES (1, 1, '2030-01-07 09:00', '2030-01-07 13:00');

    INSERT INTO Turno (IdPaciente, IdOdontologa, FechaHoraInicio, FechaHoraFin)
    VALUES (@P, 1, '2030-01-07 10:00', '2030-01-07 10:30');
    SET @IdTurno = SCOPE_IDENTITY();
    INSERT INTO Turno (IdPaciente, IdOdontologa, FechaHoraInicio, FechaHoraFin)
    VALUES (@P, 1, '2030-01-07 10:30', '2030-01-07 11:00');
    SET @IdTurno2 = SCOPE_IDENTITY();

    INSERT INTO Disponibilidad (IdOdontologa, IdUsuarioCreador, FechaHoraInicio, FechaHoraFin, Estado)
    VALUES (1, 1, '2030-01-07 10:00', '2030-01-07 11:00', 'Bloqueada');

    IF (SELECT COUNT(*) FROM Turno
        WHERE IdTurno IN (@IdTurno, @IdTurno2) AND TieneConflictoHorario = 1) <> 2
        THROW 50999, 'Los dos turnos no quedaron marcados en conflicto.', 1;

    IF (SELECT COUNT(*) FROM Notificacion
        WHERE IdTurno IN (@IdTurno, @IdTurno2) AND Tipo = 'ConflictoHorario'
          AND RolDestino = 'Recepcionista' AND Estado = 'Pendiente') <> 2
        THROW 50999, 'No se creo una notificacion pendiente por cada turno.', 1;

    IF NOT EXISTS (SELECT 1 FROM HistorialTurno
                   WHERE IdTurno = @IdTurno AND TipoCambio = 'Conflicto detectado')
        THROW 50999, 'El conflicto no quedo en HistorialTurno.', 1;

    -- El turno no se reprogramó.
    IF NOT EXISTS (SELECT 1 FROM Turno
                   WHERE IdTurno = @IdTurno AND FechaHoraInicio = '2030-01-07 10:00'
                     AND EstadoTurno = 'Reservado')
        THROW 50999, 'El turno cambio de horario o de estado.', 1;

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Borrar la disponibilidad de un turno: se acepta y se marca';
SET @Esperado = N'Permitido';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Disponibilidad (IdOdontologa, IdUsuarioCreador, FechaHoraInicio, FechaHoraFin)
    VALUES (1, 1, '2030-01-07 09:00', '2030-01-07 13:00');
    SET @IdDisp = SCOPE_IDENTITY();

    INSERT INTO Turno (IdPaciente, IdOdontologa, FechaHoraInicio, FechaHoraFin)
    VALUES (@P, 1, '2030-01-07 10:00', '2030-01-07 10:30');
    SET @IdTurno = SCOPE_IDENTITY();

    DELETE FROM Disponibilidad WHERE IdDisponibilidad = @IdDisp;

    IF NOT EXISTS (SELECT 1 FROM Turno WHERE IdTurno = @IdTurno AND TieneConflictoHorario = 1)
        THROW 50999, 'El turno no quedo marcado en conflicto.', 1;

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Achicar una disponibilidad dejando afuera un turno: se marca solo ese';
SET @Esperado = N'Permitido';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Disponibilidad (IdOdontologa, IdUsuarioCreador, FechaHoraInicio, FechaHoraFin)
    VALUES (1, 1, '2030-01-07 09:00', '2030-01-07 13:00');
    SET @IdDisp = SCOPE_IDENTITY();

    INSERT INTO Turno (IdPaciente, IdOdontologa, FechaHoraInicio, FechaHoraFin)
    VALUES (@P, 1, '2030-01-07 10:00', '2030-01-07 10:30');
    SET @IdTurno = SCOPE_IDENTITY();
    INSERT INTO Turno (IdPaciente, IdOdontologa, FechaHoraInicio, FechaHoraFin)
    VALUES (@P, 1, '2030-01-07 12:00', '2030-01-07 12:30');
    SET @IdTurno2 = SCOPE_IDENTITY();

    UPDATE Disponibilidad SET FechaHoraFin = '2030-01-07 12:00' WHERE IdDisponibilidad = @IdDisp;

    IF NOT EXISTS (SELECT 1 FROM Turno WHERE IdTurno = @IdTurno2 AND TieneConflictoHorario = 1)
        THROW 50999, 'El turno de las 12:00 no quedo marcado.', 1;
    IF EXISTS (SELECT 1 FROM Turno WHERE IdTurno = @IdTurno AND TieneConflictoHorario = 1)
        THROW 50999, 'Se marco el turno de las 10:00, que no estaba afectado.', 1;

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Cambios que no afectan turnos no marcan ni avisan';
SET @Esperado = N'Permitido';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Disponibilidad (IdOdontologa, IdUsuarioCreador, FechaHoraInicio, FechaHoraFin)
    VALUES (1, 1, '2030-01-07 09:00', '2030-01-07 13:00');
    SET @IdDisp = SCOPE_IDENTITY();

    INSERT INTO Turno (IdPaciente, IdOdontologa, FechaHoraInicio, FechaHoraFin)
    VALUES (@P, 1, '2030-01-07 10:00', '2030-01-07 10:30');
    SET @IdTurno = SCOPE_IDENTITY();

    UPDATE Disponibilidad SET FechaHoraFin = '2030-01-07 12:00' WHERE IdDisponibilidad = @IdDisp;
    INSERT INTO Disponibilidad (IdOdontologa, IdUsuarioCreador, FechaHoraInicio, FechaHoraFin, Estado)
    VALUES (1, 1, '2030-01-07 11:00', '2030-01-07 12:00', 'Bloqueada');

    IF EXISTS (SELECT 1 FROM Turno WHERE IdTurno = @IdTurno AND TieneConflictoHorario = 1)
        THROW 50999, 'Se marco un turno que no estaba afectado.', 1;
    IF EXISTS (SELECT 1 FROM Notificacion WHERE IdTurno = @IdTurno)
        THROW 50999, 'Se creo una notificacion sin conflicto.', 1;

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Un turno cancelado no genera conflicto';
SET @Esperado = N'Permitido';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Disponibilidad (IdOdontologa, IdUsuarioCreador, FechaHoraInicio, FechaHoraFin)
    VALUES (1, 1, '2030-01-07 09:00', '2030-01-07 13:00');
    SET @IdDisp = SCOPE_IDENTITY();

    INSERT INTO Turno (IdPaciente, IdOdontologa, FechaHoraInicio, FechaHoraFin)
    VALUES (@P, 1, '2030-01-07 10:00', '2030-01-07 10:30');
    SET @IdTurno = SCOPE_IDENTITY();
    UPDATE Turno SET EstadoTurno = 'Cancelado', MotivoCancelacion = N'Prueba'
    WHERE IdTurno = @IdTurno;

    DELETE FROM Disponibilidad WHERE IdDisponibilidad = @IdDisp;

    IF EXISTS (SELECT 1 FROM Notificacion WHERE IdTurno = @IdTurno)
        THROW 50999, 'Se aviso por un turno cancelado.', 1;

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Un turno pasado no genera conflicto al borrar su disponibilidad';
SET @Esperado = N'Permitido';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Disponibilidad (IdOdontologa, IdUsuarioCreador, FechaHoraInicio, FechaHoraFin)
    VALUES (1, 1, '2020-01-06 09:00', '2020-01-06 13:00');
    SET @IdDisp = SCOPE_IDENTITY();

    INSERT INTO Turno (IdPaciente, IdOdontologa, FechaHoraInicio, FechaHoraFin)
    VALUES (@P, 1, '2020-01-06 10:00', '2020-01-06 10:30');
    SET @IdTurno = SCOPE_IDENTITY();

    DELETE FROM Disponibilidad WHERE IdDisponibilidad = @IdDisp;

    IF EXISTS (SELECT 1 FROM Turno WHERE IdTurno = @IdTurno AND TieneConflictoHorario = 1)
        THROW 50999, 'Se marco un turno pasado.', 1;

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Un segundo cambio sobre un turno ya marcado no duplica el aviso';
SET @Esperado = N'Permitido';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Disponibilidad (IdOdontologa, IdUsuarioCreador, FechaHoraInicio, FechaHoraFin)
    VALUES (1, 1, '2030-01-07 09:00', '2030-01-07 13:00');

    INSERT INTO Turno (IdPaciente, IdOdontologa, FechaHoraInicio, FechaHoraFin)
    VALUES (@P, 1, '2030-01-07 10:00', '2030-01-07 10:30');
    SET @IdTurno = SCOPE_IDENTITY();

    INSERT INTO Disponibilidad (IdOdontologa, IdUsuarioCreador, FechaHoraInicio, FechaHoraFin, Estado)
    VALUES (1, 1, '2030-01-07 10:00', '2030-01-07 11:00', 'Bloqueada');
    INSERT INTO Disponibilidad (IdOdontologa, IdUsuarioCreador, FechaHoraInicio, FechaHoraFin, Estado)
    VALUES (1, 1, '2030-01-07 09:30', '2030-01-07 10:15', 'Bloqueada');

    IF (SELECT COUNT(*) FROM Notificacion WHERE IdTurno = @IdTurno) <> 1
        THROW 50999, 'Hay mas de una notificacion para el mismo conflicto.', 1;

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Quitar el bloqueo apaga la marca y resuelve el aviso';
SET @Esperado = N'Permitido';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Disponibilidad (IdOdontologa, IdUsuarioCreador, FechaHoraInicio, FechaHoraFin)
    VALUES (1, 1, '2030-01-07 09:00', '2030-01-07 13:00');

    INSERT INTO Turno (IdPaciente, IdOdontologa, FechaHoraInicio, FechaHoraFin)
    VALUES (@P, 1, '2030-01-07 10:00', '2030-01-07 10:30');
    SET @IdTurno = SCOPE_IDENTITY();

    INSERT INTO Disponibilidad (IdOdontologa, IdUsuarioCreador, FechaHoraInicio, FechaHoraFin, Estado)
    VALUES (1, 1, '2030-01-07 10:00', '2030-01-07 11:00', 'Bloqueada');
    SET @IdBloqueo = SCOPE_IDENTITY();

    DELETE FROM Disponibilidad WHERE IdDisponibilidad = @IdBloqueo;

    IF EXISTS (SELECT 1 FROM Turno WHERE IdTurno = @IdTurno AND TieneConflictoHorario = 1)
        THROW 50999, 'La marca de conflicto no se apago.', 1;
    IF NOT EXISTS (SELECT 1 FROM Notificacion
                   WHERE IdTurno = @IdTurno AND Estado = 'Resuelta' AND FechaRevision IS NOT NULL)
        THROW 50999, 'La notificacion no quedo resuelta.', 1;
    IF NOT EXISTS (SELECT 1 FROM HistorialTurno
                   WHERE IdTurno = @IdTurno AND TipoCambio = 'Conflicto resuelto')
        THROW 50999, 'La resolucion no quedo en HistorialTurno.', 1;

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Reprogramar un turno en conflicto a un horario libre lo resuelve';
SET @Esperado = N'Permitido';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Disponibilidad (IdOdontologa, IdUsuarioCreador, FechaHoraInicio, FechaHoraFin)
    VALUES (1, 1, '2030-01-07 09:00', '2030-01-07 13:00');

    INSERT INTO Turno (IdPaciente, IdOdontologa, FechaHoraInicio, FechaHoraFin)
    VALUES (@P, 1, '2030-01-07 10:00', '2030-01-07 10:30');
    SET @IdTurno = SCOPE_IDENTITY();

    INSERT INTO Disponibilidad (IdOdontologa, IdUsuarioCreador, FechaHoraInicio, FechaHoraFin, Estado)
    VALUES (1, 1, '2030-01-07 10:00', '2030-01-07 11:00', 'Bloqueada');

    -- La recepcionista lo pasa a las 12:00.
    UPDATE Turno SET FechaHoraInicio = '2030-01-07 12:00', FechaHoraFin = '2030-01-07 12:30'
    WHERE IdTurno = @IdTurno;

    IF EXISTS (SELECT 1 FROM Turno WHERE IdTurno = @IdTurno AND TieneConflictoHorario = 1)
        THROW 50999, 'La marca de conflicto no se apago.', 1;
    IF NOT EXISTS (SELECT 1 FROM Notificacion WHERE IdTurno = @IdTurno AND Estado = 'Resuelta')
        THROW 50999, 'La notificacion no quedo resuelta.', 1;

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Reprogramar un turno en conflicto a otro horario bloqueado';
SET @Esperado = N'Error 50005';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Disponibilidad (IdOdontologa, IdUsuarioCreador, FechaHoraInicio, FechaHoraFin)
    VALUES (1, 1, '2030-01-07 09:00', '2030-01-07 13:00');

    INSERT INTO Turno (IdPaciente, IdOdontologa, FechaHoraInicio, FechaHoraFin)
    VALUES (@P, 1, '2030-01-07 10:00', '2030-01-07 10:30');
    SET @IdTurno = SCOPE_IDENTITY();

    INSERT INTO Disponibilidad (IdOdontologa, IdUsuarioCreador, FechaHoraInicio, FechaHoraFin, Estado)
    VALUES (1, 1, '2030-01-07 10:00', '2030-01-07 11:00', 'Bloqueada');

    UPDATE Turno SET FechaHoraInicio = '2030-01-07 10:30', FechaHoraFin = '2030-01-07 11:00'
    WHERE IdTurno = @IdTurno;

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Cancelar un turno en conflicto lo resuelve';
SET @Esperado = N'Permitido';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Disponibilidad (IdOdontologa, IdUsuarioCreador, FechaHoraInicio, FechaHoraFin)
    VALUES (1, 1, '2030-01-07 09:00', '2030-01-07 13:00');

    INSERT INTO Turno (IdPaciente, IdOdontologa, FechaHoraInicio, FechaHoraFin)
    VALUES (@P, 1, '2030-01-07 10:00', '2030-01-07 10:30');
    SET @IdTurno = SCOPE_IDENTITY();

    INSERT INTO Disponibilidad (IdOdontologa, IdUsuarioCreador, FechaHoraInicio, FechaHoraFin, Estado)
    VALUES (1, 1, '2030-01-07 10:00', '2030-01-07 11:00', 'Bloqueada');

    UPDATE Turno SET EstadoTurno = 'Cancelado', MotivoCancelacion = N'La odontóloga no atiende ese día'
    WHERE IdTurno = @IdTurno;

    IF EXISTS (SELECT 1 FROM Turno WHERE IdTurno = @IdTurno AND TieneConflictoHorario = 1)
        THROW 50999, 'La marca de conflicto no se apago.', 1;
    IF NOT EXISTS (SELECT 1 FROM Notificacion WHERE IdTurno = @IdTurno AND Estado = 'Resuelta')
        THROW 50999, 'La notificacion no quedo resuelta.', 1;

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Registrar la llegada en un turno en conflicto (la marca sigue)';
SET @Esperado = N'Permitido';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Disponibilidad (IdOdontologa, IdUsuarioCreador, FechaHoraInicio, FechaHoraFin)
    VALUES (1, 1, '2030-01-07 09:00', '2030-01-07 13:00');

    INSERT INTO Turno (IdPaciente, IdOdontologa, FechaHoraInicio, FechaHoraFin)
    VALUES (@P, 1, '2030-01-07 10:00', '2030-01-07 10:30');
    SET @IdTurno = SCOPE_IDENTITY();

    INSERT INTO Disponibilidad (IdOdontologa, IdUsuarioCreador, FechaHoraInicio, FechaHoraFin, Estado)
    VALUES (1, 1, '2030-01-07 10:00', '2030-01-07 11:00', 'Bloqueada');

    UPDATE Turno
    SET EstadoAsistencia = 'Presente', HoraLlegada = '2030-01-07 09:55', IdUsuarioRegistroLlegada = 1
    WHERE IdTurno = @IdTurno;

    IF NOT EXISTS (SELECT 1 FROM Turno WHERE IdTurno = @IdTurno AND TieneConflictoHorario = 1)
        THROW 50999, 'La marca se apago sin resolver el conflicto.', 1;

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Cambiar la disponibilidad que afecta turnos sin identificar al usuario';
SET @Esperado = N'Error 50007';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Disponibilidad (IdOdontologa, IdUsuarioCreador, FechaHoraInicio, FechaHoraFin)
    VALUES (1, 1, '2030-01-07 09:00', '2030-01-07 13:00');

    INSERT INTO Turno (IdPaciente, IdOdontologa, FechaHoraInicio, FechaHoraFin)
    VALUES (@P, 1, '2030-01-07 10:00', '2030-01-07 10:30');

    EXEC sp_set_session_context 'IdUsuario', NULL;
    INSERT INTO Disponibilidad (IdOdontologa, IdUsuarioCreador, FechaHoraInicio, FechaHoraFin, Estado)
    VALUES (1, 1, '2030-01-07 10:00', '2030-01-07 11:00', 'Bloqueada');

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;
EXEC sp_set_session_context 'IdUsuario', 1;

------------------------------------------------------------------
SET @Prueba = N'Sigue sin permitirse dos notificaciones del mismo tipo para una consulta';
SET @Esperado = N'Error 2601';  -- 2601 = clave duplicada en un índice único
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Notificacion (IdConsulta, RolDestino, Tipo, Mensaje)
    VALUES (1, 'Odontologa', 'Prueba', N'Primera');
    INSERT INTO Notificacion (IdConsulta, RolDestino, Tipo, Mensaje)
    VALUES (1, 'Odontologa', 'Prueba', N'Segunda');

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Notificación sin consulta ni turno';
SET @Esperado = N'Error 547';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Notificacion (RolDestino, Tipo, Mensaje)
    VALUES ('Recepcionista', 'Prueba', N'Sin referencia');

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
