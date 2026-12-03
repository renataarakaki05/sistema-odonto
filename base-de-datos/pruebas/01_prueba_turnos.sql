/*
  Pruebas de turnos y asistencia
  ------------------------------
  Triggers: TR_Turno_EvitarSuperposicion, TR_Turno_ValidarDisponibilidad,
            TR_Turno_RegistrarHistorial, TR_Turno_ValidarRoles, TR_Turno_ValidarDeuda,
            TR_Disponibilidad_ValidarOdontologa, TR_Usuario_ProtegerRolOdontologa
  Restricciones CHECK de Turno (llegada y confirmación de la atención)
  Procedimiento: usp_CrearTurno (duración de 30 minutos por defecto)

  Cada prueba corre dentro de una transacción que se deshace (ROLLBACK),
  así que la base queda igual que antes. Solo avanzan los contadores IDENTITY.
  Los resultados se juntan en una variable de tabla, que no se ve afectada
  por el ROLLBACK, y se muestran al final.

  Requisito: que exista el usuario 1 con rol Odontologa. El paciente de prueba lo crea el script.

  Resultado:
    OK    -> la base se comportó como se esperaba.
    FALLA -> no se comportó como se esperaba. Las pruebas marcadas [Hueco]
             muestran reglas de negocio que la base todavía no controla.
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
DECLARE @IdTurno INT, @IdTurno2 INT, @IdRecep INT, @IdPac2 INT;

-- Usuario que opera (lo exige TR_Turno_RegistrarHistorial)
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
SET @Prueba = N'Turno dentro de la disponibilidad se crea y queda en el historial';
SET @Esperado = N'Permitido';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Disponibilidad (IdOdontologa, IdUsuarioCreador, FechaHoraInicio, FechaHoraFin)
    VALUES (1, 1, '2030-01-07 09:00', '2030-01-07 13:00');

    INSERT INTO Turno (IdPaciente, IdOdontologa, FechaHoraInicio, FechaHoraFin)
    VALUES (@P, 1, '2030-01-07 10:00', '2030-01-07 10:30');
    SET @IdTurno = SCOPE_IDENTITY();

    IF NOT EXISTS (SELECT 1 FROM HistorialTurno
                   WHERE IdTurno = @IdTurno AND TipoCambio = 'Creacion' AND IdUsuario = 1)
        THROW 50999, 'El turno se creo pero no quedo en HistorialTurno.', 1;

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Turno fuera de la disponibilidad';
SET @Esperado = N'Error 50005';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Disponibilidad (IdOdontologa, IdUsuarioCreador, FechaHoraInicio, FechaHoraFin)
    VALUES (1, 1, '2030-01-07 09:00', '2030-01-07 13:00');

    INSERT INTO Turno (IdPaciente, IdOdontologa, FechaHoraInicio, FechaHoraFin)
    VALUES (@P, 1, '2030-01-07 15:00', '2030-01-07 15:30');

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Turno que se cruza con un horario bloqueado';
SET @Esperado = N'Error 50005';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Disponibilidad (IdOdontologa, IdUsuarioCreador, FechaHoraInicio, FechaHoraFin, Estado)
    VALUES (1, 1, '2030-01-07 09:00', '2030-01-07 13:00', 'Disponible'),
           (1, 1, '2030-01-07 11:00', '2030-01-07 12:00', 'Bloqueada');

    INSERT INTO Turno (IdPaciente, IdOdontologa, FechaHoraInicio, FechaHoraFin)
    VALUES (@P, 1, '2030-01-07 11:15', '2030-01-07 11:45');

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Turno superpuesto con otro reservado';
SET @Esperado = N'Error 50004';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Disponibilidad (IdOdontologa, IdUsuarioCreador, FechaHoraInicio, FechaHoraFin)
    VALUES (1, 1, '2030-01-07 09:00', '2030-01-07 13:00');

    INSERT INTO Turno (IdPaciente, IdOdontologa, FechaHoraInicio, FechaHoraFin)
    VALUES (@P, 1, '2030-01-07 10:00', '2030-01-07 10:30');
    INSERT INTO Turno (IdPaciente, IdOdontologa, FechaHoraInicio, FechaHoraFin)
    VALUES (@P, 1, '2030-01-07 10:15', '2030-01-07 10:45');

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Turnos contiguos (10:00-10:30 y 10:30-11:00)';
SET @Esperado = N'Permitido';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Disponibilidad (IdOdontologa, IdUsuarioCreador, FechaHoraInicio, FechaHoraFin)
    VALUES (1, 1, '2030-01-07 09:00', '2030-01-07 13:00');

    INSERT INTO Turno (IdPaciente, IdOdontologa, FechaHoraInicio, FechaHoraFin)
    VALUES (@P, 1, '2030-01-07 10:00', '2030-01-07 10:30');
    INSERT INTO Turno (IdPaciente, IdOdontologa, FechaHoraInicio, FechaHoraFin)
    VALUES (@P, 1, '2030-01-07 10:30', '2030-01-07 11:00');

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Cancelar con motivo libera el horario y queda en el historial';
SET @Esperado = N'Permitido';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Disponibilidad (IdOdontologa, IdUsuarioCreador, FechaHoraInicio, FechaHoraFin)
    VALUES (1, 1, '2030-01-07 09:00', '2030-01-07 13:00');

    INSERT INTO Turno (IdPaciente, IdOdontologa, FechaHoraInicio, FechaHoraFin)
    VALUES (@P, 1, '2030-01-07 10:00', '2030-01-07 10:30');
    SET @IdTurno = SCOPE_IDENTITY();

    UPDATE Turno
    SET EstadoTurno = 'Cancelado', MotivoCancelacion = N'El paciente aviso que no puede venir'
    WHERE IdTurno = @IdTurno;

    -- Otro turno en el mismo horario ya no debe chocar.
    INSERT INTO Turno (IdPaciente, IdOdontologa, FechaHoraInicio, FechaHoraFin)
    VALUES (@P, 1, '2030-01-07 10:00', '2030-01-07 10:30');

    IF NOT EXISTS (SELECT 1 FROM HistorialTurno
                   WHERE IdTurno = @IdTurno AND TipoCambio = 'Cambio de estado'
                     AND EstadoAnterior = 'Reservado' AND EstadoNuevo = 'Cancelado'
                     AND Observaciones = N'El paciente aviso que no puede venir')
        THROW 50999, 'La cancelacion no quedo bien registrada en HistorialTurno.', 1;

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Cancelar sin motivo';
SET @Esperado = N'Error 50008';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Disponibilidad (IdOdontologa, IdUsuarioCreador, FechaHoraInicio, FechaHoraFin)
    VALUES (1, 1, '2030-01-07 09:00', '2030-01-07 13:00');

    INSERT INTO Turno (IdPaciente, IdOdontologa, FechaHoraInicio, FechaHoraFin)
    VALUES (@P, 1, '2030-01-07 10:00', '2030-01-07 10:30');
    SET @IdTurno = SCOPE_IDENTITY();

    UPDATE Turno SET EstadoTurno = 'Cancelado', MotivoCancelacion = N'   '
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
SET @Prueba = N'Reprogramar guarda horario anterior y nuevo en el historial';
SET @Esperado = N'Permitido';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Disponibilidad (IdOdontologa, IdUsuarioCreador, FechaHoraInicio, FechaHoraFin)
    VALUES (1, 1, '2030-01-07 09:00', '2030-01-07 13:00');

    INSERT INTO Turno (IdPaciente, IdOdontologa, FechaHoraInicio, FechaHoraFin)
    VALUES (@P, 1, '2030-01-07 09:00', '2030-01-07 09:30');
    SET @IdTurno = SCOPE_IDENTITY();

    UPDATE Turno SET FechaHoraInicio = '2030-01-07 11:00', FechaHoraFin = '2030-01-07 11:30'
    WHERE IdTurno = @IdTurno;

    IF NOT EXISTS (SELECT 1 FROM HistorialTurno
                   WHERE IdTurno = @IdTurno AND TipoCambio = 'Cambio de horario'
                     AND FechaHoraInicioAnterior = '2030-01-07 09:00'
                     AND FechaHoraInicioNueva = '2030-01-07 11:00')
        THROW 50999, 'La reprogramacion no quedo bien registrada en HistorialTurno.', 1;

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Crear un turno sin identificar al usuario';
SET @Esperado = N'Error 50007';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Disponibilidad (IdOdontologa, IdUsuarioCreador, FechaHoraInicio, FechaHoraFin)
    VALUES (1, 1, '2030-01-07 09:00', '2030-01-07 13:00');

    EXEC sp_set_session_context 'IdUsuario', NULL;
    INSERT INTO Turno (IdPaciente, IdOdontologa, FechaHoraInicio, FechaHoraFin)
    VALUES (@P, 1, '2030-01-07 10:00', '2030-01-07 10:30');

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
SET @Prueba = N'Registrar llegada (Presente) y confirmar la atención';
SET @Esperado = N'Permitido';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Disponibilidad (IdOdontologa, IdUsuarioCreador, FechaHoraInicio, FechaHoraFin)
    VALUES (1, 1, '2030-01-07 09:00', '2030-01-07 13:00');

    INSERT INTO Turno (IdPaciente, IdOdontologa, FechaHoraInicio, FechaHoraFin)
    VALUES (@P, 1, '2030-01-07 10:00', '2030-01-07 10:30');
    SET @IdTurno = SCOPE_IDENTITY();

    -- La recepcionista registra la llegada...
    UPDATE Turno
    SET EstadoAsistencia = 'Presente', HoraLlegada = '2030-01-07 09:55', IdUsuarioRegistroLlegada = 1
    WHERE IdTurno = @IdTurno;

    -- ...y después la odontóloga confirma que atendió.
    UPDATE Turno
    SET ConsultaRealizada = 1, IdUsuarioConfirmaConsulta = 1,
        FechaHoraConfirmacionConsulta = '2030-01-07 10:30'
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
SET @Prueba = N'Marcar Presente sin hora de llegada';
SET @Esperado = N'Error 547';  -- 547 = violación de una restricción CHECK
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Disponibilidad (IdOdontologa, IdUsuarioCreador, FechaHoraInicio, FechaHoraFin)
    VALUES (1, 1, '2030-01-07 09:00', '2030-01-07 13:00');

    INSERT INTO Turno (IdPaciente, IdOdontologa, FechaHoraInicio, FechaHoraFin)
    VALUES (@P, 1, '2030-01-07 10:00', '2030-01-07 10:30');
    SET @IdTurno = SCOPE_IDENTITY();

    UPDATE Turno SET EstadoAsistencia = 'Presente' WHERE IdTurno = @IdTurno;

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Confirmar la atención sin indicar quién confirma';
SET @Esperado = N'Error 547';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Disponibilidad (IdOdontologa, IdUsuarioCreador, FechaHoraInicio, FechaHoraFin)
    VALUES (1, 1, '2030-01-07 09:00', '2030-01-07 13:00');

    INSERT INTO Turno (IdPaciente, IdOdontologa, FechaHoraInicio, FechaHoraFin)
    VALUES (@P, 1, '2030-01-07 10:00', '2030-01-07 10:30');
    SET @IdTurno = SCOPE_IDENTITY();

    UPDATE Turno SET ConsultaRealizada = 1 WHERE IdTurno = @IdTurno;

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
-- Roles y coherencia del turno (migración 04)
------------------------------------------------------------------
SET @Prueba = N'Confirmar la atención de un paciente marcado Ausente';
SET @Esperado = N'Error 547';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Disponibilidad (IdOdontologa, IdUsuarioCreador, FechaHoraInicio, FechaHoraFin)
    VALUES (1, 1, '2030-01-07 09:00', '2030-01-07 13:00');

    INSERT INTO Turno (IdPaciente, IdOdontologa, FechaHoraInicio, FechaHoraFin)
    VALUES (@P, 1, '2030-01-07 10:00', '2030-01-07 10:30');
    SET @IdTurno = SCOPE_IDENTITY();

    UPDATE Turno
    SET EstadoAsistencia = 'Ausente', ConsultaRealizada = 1, IdUsuarioConfirmaConsulta = 1,
        FechaHoraConfirmacionConsulta = '2030-01-07 10:30'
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
SET @Prueba = N'Confirmar la atención sin registrar antes la llegada';
SET @Esperado = N'Error 547';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Disponibilidad (IdOdontologa, IdUsuarioCreador, FechaHoraInicio, FechaHoraFin)
    VALUES (1, 1, '2030-01-07 09:00', '2030-01-07 13:00');

    INSERT INTO Turno (IdPaciente, IdOdontologa, FechaHoraInicio, FechaHoraFin)
    VALUES (@P, 1, '2030-01-07 10:00', '2030-01-07 10:30');
    SET @IdTurno = SCOPE_IDENTITY();

    UPDATE Turno
    SET ConsultaRealizada = 1, IdUsuarioConfirmaConsulta = 1,
        FechaHoraConfirmacionConsulta = '2030-01-07 10:30'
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
SET @Prueba = N'Confirmar la atención de un paciente que llegó tarde';
SET @Esperado = N'Permitido';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Disponibilidad (IdOdontologa, IdUsuarioCreador, FechaHoraInicio, FechaHoraFin)
    VALUES (1, 1, '2030-01-07 09:00', '2030-01-07 13:00');

    INSERT INTO Turno (IdPaciente, IdOdontologa, FechaHoraInicio, FechaHoraFin)
    VALUES (@P, 1, '2030-01-07 10:00', '2030-01-07 10:30');
    SET @IdTurno = SCOPE_IDENTITY();

    UPDATE Turno
    SET EstadoAsistencia = 'Tardanza', HoraLlegada = '2030-01-07 10:12', IdUsuarioRegistroLlegada = 1
    WHERE IdTurno = @IdTurno;
    UPDATE Turno
    SET ConsultaRealizada = 1, IdUsuarioConfirmaConsulta = 1,
        FechaHoraConfirmacionConsulta = '2030-01-07 10:40'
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
-- Hasta la migración 07 esto daba Error 50012. Desde la 08, "ambas pueden hacer todo".
SET @Prueba = N'Una recepcionista confirma la atención';
SET @Esperado = N'Permitido';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Usuario (Nombre, Email, ContrasenaHash, Rol)
    VALUES ('Recepcionista Prueba', 'recepcion.prueba@ejemplo.com', 'HASH_FICTICIO', 'Recepcionista');
    SET @IdRecep = SCOPE_IDENTITY();

    INSERT INTO Disponibilidad (IdOdontologa, IdUsuarioCreador, FechaHoraInicio, FechaHoraFin)
    VALUES (1, 1, '2030-01-07 09:00', '2030-01-07 13:00');

    INSERT INTO Turno (IdPaciente, IdOdontologa, FechaHoraInicio, FechaHoraFin)
    VALUES (@P, 1, '2030-01-07 10:00', '2030-01-07 10:30');
    SET @IdTurno = SCOPE_IDENTITY();

    UPDATE Turno
    SET EstadoAsistencia = 'Presente', HoraLlegada = '2030-01-07 09:55', IdUsuarioRegistroLlegada = @IdRecep,
        ConsultaRealizada = 1, IdUsuarioConfirmaConsulta = @IdRecep,
        FechaHoraConfirmacionConsulta = '2030-01-07 10:30'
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
SET @Prueba = N'La recepcionista registra la llegada y la odontóloga confirma';
SET @Esperado = N'Permitido';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Usuario (Nombre, Email, ContrasenaHash, Rol)
    VALUES ('Recepcionista Prueba', 'recepcion.prueba@ejemplo.com', 'HASH_FICTICIO', 'Recepcionista');
    SET @IdRecep = SCOPE_IDENTITY();

    INSERT INTO Disponibilidad (IdOdontologa, IdUsuarioCreador, FechaHoraInicio, FechaHoraFin)
    VALUES (1, @IdRecep, '2030-01-07 09:00', '2030-01-07 13:00');

    INSERT INTO Turno (IdPaciente, IdOdontologa, FechaHoraInicio, FechaHoraFin)
    VALUES (@P, 1, '2030-01-07 10:00', '2030-01-07 10:30');
    SET @IdTurno = SCOPE_IDENTITY();

    UPDATE Turno
    SET EstadoAsistencia = 'Presente', HoraLlegada = '2030-01-07 09:55', IdUsuarioRegistroLlegada = @IdRecep
    WHERE IdTurno = @IdTurno;
    UPDATE Turno
    SET ConsultaRealizada = 1, IdUsuarioConfirmaConsulta = 1,
        FechaHoraConfirmacionConsulta = '2030-01-07 10:30'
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
SET @Prueba = N'Dar un turno con una recepcionista como odontóloga';
SET @Esperado = N'Error 50011';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Usuario (Nombre, Email, ContrasenaHash, Rol)
    VALUES ('Recepcionista Prueba', 'recepcion.prueba@ejemplo.com', 'HASH_FICTICIO', 'Recepcionista');
    SET @IdRecep = SCOPE_IDENTITY();

    INSERT INTO Turno (IdPaciente, IdOdontologa, FechaHoraInicio, FechaHoraFin)
    VALUES (@P, @IdRecep, '2030-01-07 10:00', '2030-01-07 10:30');

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Cargar disponibilidad a nombre de una recepcionista';
SET @Esperado = N'Error 50011';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Usuario (Nombre, Email, ContrasenaHash, Rol)
    VALUES ('Recepcionista Prueba', 'recepcion.prueba@ejemplo.com', 'HASH_FICTICIO', 'Recepcionista');
    SET @IdRecep = SCOPE_IDENTITY();

    INSERT INTO Disponibilidad (IdOdontologa, IdUsuarioCreador, FechaHoraInicio, FechaHoraFin)
    VALUES (@IdRecep, 1, '2030-01-07 09:00', '2030-01-07 13:00');

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Cambiar el rol de una odontóloga que tiene disponibilidad cargada';
SET @Esperado = N'Error 50014';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Disponibilidad (IdOdontologa, IdUsuarioCreador, FechaHoraInicio, FechaHoraFin)
    VALUES (1, 1, '2030-01-07 09:00', '2030-01-07 13:00');

    UPDATE Usuario SET Rol = 'Recepcionista' WHERE IdUsuario = 1;

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Cambiar el rol de una odontóloga recién cargada, sin actividad';
SET @Esperado = N'Permitido';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Usuario (Nombre, Email, ContrasenaHash, Rol)
    VALUES ('Cargada por error', 'error.prueba@ejemplo.com', 'HASH_FICTICIO', 'Odontologa');
    SET @IdRecep = SCOPE_IDENTITY();

    UPDATE Usuario SET Rol = 'Recepcionista' WHERE IdUsuario = @IdRecep;

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'usp_CrearTurno sin duración: el turno dura 30 minutos';
SET @Esperado = N'Permitido';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Disponibilidad (IdOdontologa, IdUsuarioCreador, FechaHoraInicio, FechaHoraFin)
    VALUES (1, 1, '2030-01-07 09:00', '2030-01-07 13:00');

    EXEC usp_CrearTurno
        @IdPaciente = @P, @IdOdontologa = 1, @FechaHoraInicio = '2030-01-07 10:00',
        @IdTurno = @IdTurno OUTPUT;

    IF NOT EXISTS (SELECT 1 FROM Turno
                   WHERE IdTurno = @IdTurno AND FechaHoraFin = '2030-01-07 10:30')
        THROW 50999, 'El turno no termina a las 10:30.', 1;

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'usp_CrearTurno con duración de 45 minutos';
SET @Esperado = N'Permitido';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Disponibilidad (IdOdontologa, IdUsuarioCreador, FechaHoraInicio, FechaHoraFin)
    VALUES (1, 1, '2030-01-07 09:00', '2030-01-07 13:00');

    EXEC usp_CrearTurno
        @IdPaciente = @P, @IdOdontologa = 1, @FechaHoraInicio = '2030-01-07 10:00',
        @DuracionMinutos = 45, @IdTurno = @IdTurno OUTPUT;

    IF NOT EXISTS (SELECT 1 FROM Turno
                   WHERE IdTurno = @IdTurno AND FechaHoraFin = '2030-01-07 10:45')
        THROW 50999, 'El turno no termina a las 10:45.', 1;

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'usp_CrearTurno respeta las reglas: turno superpuesto';
SET @Esperado = N'Error 50004';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Disponibilidad (IdOdontologa, IdUsuarioCreador, FechaHoraInicio, FechaHoraFin)
    VALUES (1, 1, '2030-01-07 09:00', '2030-01-07 13:00');

    EXEC usp_CrearTurno @IdPaciente = @P, @IdOdontologa = 1, @FechaHoraInicio = '2030-01-07 10:00';
    EXEC usp_CrearTurno @IdPaciente = @P, @IdOdontologa = 1, @FechaHoraInicio = '2030-01-07 10:15';

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'usp_CrearTurno con duración cero';
SET @Esperado = N'Error 50015';
BEGIN TRY
    BEGIN TRANSACTION;
    EXEC usp_CrearTurno
        @IdPaciente = @P, @IdOdontologa = 1, @FechaHoraInicio = '2030-01-07 10:00',
        @DuracionMinutos = 0;

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
-- Sobreturnos (migración 08)
------------------------------------------------------------------
SET @Prueba = N'Sobreturno marcado en un horario ya ocupado';
SET @Esperado = N'Permitido';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Disponibilidad (IdOdontologa, IdUsuarioCreador, FechaHoraInicio, FechaHoraFin)
    VALUES (1, 1, '2030-01-07 09:00', '2030-01-07 13:00');
    EXEC usp_CrearTurno @IdPaciente = @P, @IdOdontologa = 1, @FechaHoraInicio = '2030-01-07 10:00';
    EXEC usp_CrearTurno @IdPaciente = @P, @IdOdontologa = 1, @FechaHoraInicio = '2030-01-07 10:00',
         @EsSobreturno = 1, @IdTurno = @IdTurno OUTPUT;

    IF NOT EXISTS (SELECT 1 FROM Turno WHERE IdTurno = @IdTurno AND EsSobreturno = 1)
        THROW 50999, 'El turno no quedo marcado como sobreturno.', 1;

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Turno común en el horario de un sobreturno (el horario principal estaba libre)';
SET @Esperado = N'Permitido';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Disponibilidad (IdOdontologa, IdUsuarioCreador, FechaHoraInicio, FechaHoraFin)
    VALUES (1, 1, '2030-01-07 09:00', '2030-01-07 13:00');
    EXEC usp_CrearTurno @IdPaciente = @P, @IdOdontologa = 1, @FechaHoraInicio = '2030-01-07 10:00',
         @EsSobreturno = 1;
    EXEC usp_CrearTurno @IdPaciente = @P, @IdOdontologa = 1, @FechaHoraInicio = '2030-01-07 10:00';

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Sobreturno fuera de la disponibilidad';
SET @Esperado = N'Error 50005';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Disponibilidad (IdOdontologa, IdUsuarioCreador, FechaHoraInicio, FechaHoraFin)
    VALUES (1, 1, '2030-01-07 09:00', '2030-01-07 13:00');
    EXEC usp_CrearTurno @IdPaciente = @P, @IdOdontologa = 1, @FechaHoraInicio = '2030-01-07 15:00',
         @EsSobreturno = 1;

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Pasar a turno común un sobreturno que se superpone con otro turno';
SET @Esperado = N'Error 50004';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Disponibilidad (IdOdontologa, IdUsuarioCreador, FechaHoraInicio, FechaHoraFin)
    VALUES (1, 1, '2030-01-07 09:00', '2030-01-07 13:00');
    EXEC usp_CrearTurno @IdPaciente = @P, @IdOdontologa = 1, @FechaHoraInicio = '2030-01-07 10:00';
    EXEC usp_CrearTurno @IdPaciente = @P, @IdOdontologa = 1, @FechaHoraInicio = '2030-01-07 10:00',
         @EsSobreturno = 1, @IdTurno = @IdTurno OUTPUT;

    UPDATE Turno SET EsSobreturno = 0 WHERE IdTurno = @IdTurno;

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
-- Deuda vencida (migración 08). Cada prueba crea un paciente con un cargo
-- impago de hace N días; vencida = más de 3 días, como en vw_AlertaDeuda.
------------------------------------------------------------------
SET @Prueba = N'Dar un turno a un paciente con deuda vencida (4 días)';
SET @Esperado = N'Error 50019';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Paciente (Nombre, Apellido, DNI) VALUES ('Paciente', 'Deuda', 'PRUEBA-DEUDA');
    SET @IdPac2 = SCOPE_IDENTITY();
    INSERT INTO Cargo (IdPaciente, IdUsuarioCreador, Descripcion, Importe, FechaCargo)
    VALUES (@IdPac2, 1, N'Control', 30000, DATEADD(DAY, -4, SYSDATETIME()));

    INSERT INTO Disponibilidad (IdOdontologa, IdUsuarioCreador, FechaHoraInicio, FechaHoraFin)
    VALUES (1, 1, '2030-01-07 09:00', '2030-01-07 13:00');
    EXEC usp_CrearTurno @IdPaciente = @IdPac2, @IdOdontologa = 1, @FechaHoraInicio = '2030-01-07 10:00';

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Dar un turno a un paciente con deuda todavía no vencida (2 días)';
SET @Esperado = N'Permitido';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Paciente (Nombre, Apellido, DNI) VALUES ('Paciente', 'Deuda', 'PRUEBA-DEUDA');
    SET @IdPac2 = SCOPE_IDENTITY();
    INSERT INTO Cargo (IdPaciente, IdUsuarioCreador, Descripcion, Importe, FechaCargo)
    VALUES (@IdPac2, 1, N'Control', 30000, DATEADD(DAY, -2, SYSDATETIME()));

    INSERT INTO Disponibilidad (IdOdontologa, IdUsuarioCreador, FechaHoraInicio, FechaHoraFin)
    VALUES (1, 1, '2030-01-07 09:00', '2030-01-07 13:00');
    EXEC usp_CrearTurno @IdPaciente = @IdPac2, @IdOdontologa = 1, @FechaHoraInicio = '2030-01-07 10:00';

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Reactivar el turno cancelado de un paciente con deuda vencida';
SET @Esperado = N'Error 50019';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Paciente (Nombre, Apellido, DNI) VALUES ('Paciente', 'Deuda', 'PRUEBA-DEUDA');
    SET @IdPac2 = SCOPE_IDENTITY();
    INSERT INTO Disponibilidad (IdOdontologa, IdUsuarioCreador, FechaHoraInicio, FechaHoraFin)
    VALUES (1, 1, '2030-01-07 09:00', '2030-01-07 13:00');
    EXEC usp_CrearTurno @IdPaciente = @IdPac2, @IdOdontologa = 1, @FechaHoraInicio = '2030-01-07 10:00',
         @IdTurno = @IdTurno OUTPUT;
    UPDATE Turno SET EstadoTurno = 'Cancelado', MotivoCancelacion = N'Prueba' WHERE IdTurno = @IdTurno;

    INSERT INTO Cargo (IdPaciente, IdUsuarioCreador, Descripcion, Importe, FechaCargo)
    VALUES (@IdPac2, 1, N'Control', 30000, DATEADD(DAY, -4, SYSDATETIME()));

    UPDATE Turno SET EstadoTurno = 'Reservado' WHERE IdTurno = @IdTurno;

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Reprogramar un turno que ya tenía un paciente con deuda vencida';
SET @Esperado = N'Permitido';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Paciente (Nombre, Apellido, DNI) VALUES ('Paciente', 'Deuda', 'PRUEBA-DEUDA');
    SET @IdPac2 = SCOPE_IDENTITY();
    INSERT INTO Disponibilidad (IdOdontologa, IdUsuarioCreador, FechaHoraInicio, FechaHoraFin)
    VALUES (1, 1, '2030-01-07 09:00', '2030-01-07 13:00');
    EXEC usp_CrearTurno @IdPaciente = @IdPac2, @IdOdontologa = 1, @FechaHoraInicio = '2030-01-07 10:00',
         @IdTurno = @IdTurno OUTPUT;

    INSERT INTO Cargo (IdPaciente, IdUsuarioCreador, Descripcion, Importe, FechaCargo)
    VALUES (@IdPac2, 1, N'Control', 30000, DATEADD(DAY, -4, SYSDATETIME()));

    UPDATE Turno SET FechaHoraInicio = '2030-01-07 11:00', FechaHoraFin = '2030-01-07 11:30'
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
EXEC sp_set_session_context 'IdUsuario', NULL;

DELETE FROM Paciente WHERE IdPaciente = @P;

SELECT Nro, Resultado, Prueba, Esperado, Obtenido FROM @R ORDER BY Nro;
