/*
  Pruebas de consultas, registros relacionados y cuestionarios
  ------------------------------------------------------------
  Trigger: TR_Consulta_Validar, TR_CuestionarioMedico_ProtegerVersiones,
           TR_Usuario_ProtegerRolOdontologa
  Claves foráneas compuestas: FK_Consulta_TurnoMismoPaciente,
           FK_Foto_ConsultaMismoPaciente, FK_Cargo_ConsultaMismoPaciente,
           FK_Comprobante_PagoMismoPaciente
  (ver base-de-datos/06_migracion_consultas_y_cuestionarios.sql)

  Cada prueba corre dentro de una transacción que se deshace (ROLLBACK).
  Mismo formato que 01_prueba_turnos.sql.

  Requisito: que exista el usuario 1 con rol Odontologa. El paciente de prueba lo crea el script.
*/
USE SistemaOdontologico;
SET NOCOUNT ON;
SET QUOTED_IDENTIFIER ON;  -- lo exigen los índices filtrados de Consulta y Notificacion

DECLARE @R TABLE (
    Nro INT IDENTITY(1,1),
    Prueba NVARCHAR(200),
    Esperado NVARCHAR(100),
    Obtenido NVARCHAR(400),
    Resultado VARCHAR(5)
);
DECLARE @Prueba NVARCHAR(200), @Esperado NVARCHAR(100);
DECLARE @IdPac2 INT, @IdRecep INT, @IdTurno INT, @IdConsulta INT, @IdPago INT,
        @IdVersion INT, @IdCuest INT;

EXEC sp_set_session_context 'IdUsuario', 1;

-- Paciente propio de las pruebas: así no se usa ningún paciente real
-- (con la migración 08, un paciente real con deuda vencida no puede recibir turnos).
DECLARE @P INT;
DELETE FROM Paciente WHERE DNI = 'PRUEBA-SUITE';  -- por si quedó de una corrida cortada
INSERT INTO Paciente (Nombre, Apellido, DNI) VALUES ('Paciente', 'Prueba', 'PRUEBA-SUITE');
SET @P = SCOPE_IDENTITY();

------------------------------------------------------------------
-- Consulta: odontóloga y turno
------------------------------------------------------------------
SET @Prueba = N'Registrar una consulta a cargo de la odontóloga';
SET @Esperado = N'Permitido';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Consulta (IdPaciente, IdOdontologa, FechaHoraConsulta, Motivo)
    VALUES (@P, 1, '2030-01-07 10:00', N'Control mensual');

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Registrar una consulta a cargo de una recepcionista';
SET @Esperado = N'Error 50016';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Usuario (Nombre, Email, ContrasenaHash, Rol)
    VALUES ('Recepcionista Prueba', 'recepcion.prueba@ejemplo.com', 'HASH_FICTICIO', 'Recepcionista');
    SET @IdRecep = SCOPE_IDENTITY();

    INSERT INTO Consulta (IdPaciente, IdOdontologa, FechaHoraConsulta)
    VALUES (@P, @IdRecep, '2030-01-07 10:00');

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Vincular la consulta al turno del mismo paciente';
SET @Esperado = N'Permitido';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Disponibilidad (IdOdontologa, IdUsuarioCreador, FechaHoraInicio, FechaHoraFin)
    VALUES (1, 1, '2030-01-07 09:00', '2030-01-07 13:00');
    EXEC usp_CrearTurno @IdPaciente = @P, @IdOdontologa = 1,
         @FechaHoraInicio = '2030-01-07 10:00', @IdTurno = @IdTurno OUTPUT;

    INSERT INTO Consulta (IdPaciente, IdOdontologa, IdTurno, FechaHoraConsulta)
    VALUES (@P, 1, @IdTurno, '2030-01-07 10:00');

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Vincular la consulta al turno de otro paciente';
SET @Esperado = N'Error 547';  -- 547 = violación de una clave foránea
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Paciente (Nombre, Apellido, DNI) VALUES ('Paciente', 'Prueba', 'PRUEBA-0002');
    SET @IdPac2 = SCOPE_IDENTITY();

    INSERT INTO Disponibilidad (IdOdontologa, IdUsuarioCreador, FechaHoraInicio, FechaHoraFin)
    VALUES (1, 1, '2030-01-07 09:00', '2030-01-07 13:00');
    EXEC usp_CrearTurno @IdPaciente = @P, @IdOdontologa = 1,
         @FechaHoraInicio = '2030-01-07 10:00', @IdTurno = @IdTurno OUTPUT;

    INSERT INTO Consulta (IdPaciente, IdOdontologa, IdTurno, FechaHoraConsulta)
    VALUES (@IdPac2, 1, @IdTurno, '2030-01-07 10:00');

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Dos consultas para el mismo turno';
SET @Esperado = N'Error 2601';  -- 2601 = clave duplicada en un índice único
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Disponibilidad (IdOdontologa, IdUsuarioCreador, FechaHoraInicio, FechaHoraFin)
    VALUES (1, 1, '2030-01-07 09:00', '2030-01-07 13:00');
    EXEC usp_CrearTurno @IdPaciente = @P, @IdOdontologa = 1,
         @FechaHoraInicio = '2030-01-07 10:00', @IdTurno = @IdTurno OUTPUT;

    INSERT INTO Consulta (IdPaciente, IdOdontologa, IdTurno, FechaHoraConsulta)
    VALUES (@P, 1, @IdTurno, '2030-01-07 10:00');
    INSERT INTO Consulta (IdPaciente, IdOdontologa, IdTurno, FechaHoraConsulta)
    VALUES (@P, 1, @IdTurno, '2030-01-07 10:05');

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Varias consultas sin turno (urgencias) para el mismo paciente';
SET @Esperado = N'Permitido';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Consulta (IdPaciente, IdOdontologa, FechaHoraConsulta)
    VALUES (@P, 1, '2030-01-07 10:00'), (@P, 1, '2030-01-08 10:00');

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Registrar una consulta sobre un turno cancelado';
SET @Esperado = N'Error 50017';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Disponibilidad (IdOdontologa, IdUsuarioCreador, FechaHoraInicio, FechaHoraFin)
    VALUES (1, 1, '2030-01-07 09:00', '2030-01-07 13:00');
    EXEC usp_CrearTurno @IdPaciente = @P, @IdOdontologa = 1,
         @FechaHoraInicio = '2030-01-07 10:00', @IdTurno = @IdTurno OUTPUT;
    UPDATE Turno SET EstadoTurno = 'Cancelado', MotivoCancelacion = N'Prueba' WHERE IdTurno = @IdTurno;

    INSERT INTO Consulta (IdPaciente, IdOdontologa, IdTurno, FechaHoraConsulta)
    VALUES (@P, 1, @IdTurno, '2030-01-07 10:00');

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Cambiar el rol de una odontóloga que tiene consultas';
SET @Esperado = N'Error 50014';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Usuario (Nombre, Email, ContrasenaHash, Rol)
    VALUES ('Odontologa Prueba', 'odontologa.prueba@ejemplo.com', 'HASH_FICTICIO', 'Odontologa');
    SET @IdRecep = SCOPE_IDENTITY();
    INSERT INTO Consulta (IdPaciente, IdOdontologa, FechaHoraConsulta)
    VALUES (@P, @IdRecep, '2030-01-07 10:00');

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
-- Registros relacionados del mismo paciente
------------------------------------------------------------------
SET @Prueba = N'Foto del paciente asociada a su consulta';
SET @Esperado = N'Permitido';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Consulta (IdPaciente, IdOdontologa, FechaHoraConsulta)
    VALUES (@P, 1, '2030-01-07 10:00');
    SET @IdConsulta = SCOPE_IDENTITY();

    INSERT INTO Foto (IdPaciente, IdConsulta, IdUsuario, RutaRelativa)
    VALUES (@P, @IdConsulta, 1, 'pacientes/1/prueba.jpg');
    -- Y otra sin consulta: solo del paciente.
    INSERT INTO Foto (IdPaciente, IdUsuario, RutaRelativa)
    VALUES (@P, 1, 'pacientes/1/prueba2.jpg');

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Foto asociada a la consulta de otro paciente';
SET @Esperado = N'Error 547';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Paciente (Nombre, Apellido, DNI) VALUES ('Paciente', 'Prueba', 'PRUEBA-0002');
    SET @IdPac2 = SCOPE_IDENTITY();
    INSERT INTO Consulta (IdPaciente, IdOdontologa, FechaHoraConsulta)
    VALUES (@P, 1, '2030-01-07 10:00');
    SET @IdConsulta = SCOPE_IDENTITY();

    INSERT INTO Foto (IdPaciente, IdConsulta, IdUsuario, RutaRelativa)
    VALUES (@IdPac2, @IdConsulta, 1, 'pacientes/2/prueba.jpg');

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Cargo asociado a la consulta de otro paciente';
SET @Esperado = N'Error 547';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Paciente (Nombre, Apellido, DNI) VALUES ('Paciente', 'Prueba', 'PRUEBA-0002');
    SET @IdPac2 = SCOPE_IDENTITY();
    INSERT INTO Consulta (IdPaciente, IdOdontologa, FechaHoraConsulta)
    VALUES (@P, 1, '2030-01-07 10:00');
    SET @IdConsulta = SCOPE_IDENTITY();

    INSERT INTO Cargo (IdPaciente, IdConsulta, IdUsuarioCreador, Descripcion, Importe)
    VALUES (@IdPac2, @IdConsulta, 1, N'Control', 30000);

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Comprobante asociado al pago de otro paciente';
SET @Esperado = N'Error 547';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Paciente (Nombre, Apellido, DNI) VALUES ('Paciente', 'Prueba', 'PRUEBA-0002');
    SET @IdPac2 = SCOPE_IDENTITY();
    INSERT INTO Pago (IdPaciente, IdUsuario, Importe, MetodoPago) VALUES (@P, 1, 10000, 'Transferencia');
    SET @IdPago = SCOPE_IDENTITY();

    INSERT INTO ComprobantePago (IdPaciente, IdPago, RutaRelativa)
    VALUES (@IdPac2, @IdPago, 'comprobantes/prueba.pdf');

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Cambiar el paciente de una consulta que ya tiene fotos';
SET @Esperado = N'Error 547';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Paciente (Nombre, Apellido, DNI) VALUES ('Paciente', 'Prueba', 'PRUEBA-0002');
    SET @IdPac2 = SCOPE_IDENTITY();
    INSERT INTO Consulta (IdPaciente, IdOdontologa, FechaHoraConsulta)
    VALUES (@P, 1, '2030-01-07 10:00');
    SET @IdConsulta = SCOPE_IDENTITY();
    INSERT INTO Foto (IdPaciente, IdConsulta, IdUsuario, RutaRelativa)
    VALUES (@P, @IdConsulta, 1, 'pacientes/1/prueba.jpg');

    UPDATE Consulta SET IdPaciente = @IdPac2 WHERE IdConsulta = @IdConsulta;

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
-- Cuestionario médico
------------------------------------------------------------------
SET @Prueba = N'Completar el cuestionario dos veces: quedan las dos versiones';
SET @Esperado = N'Permitido';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO VersionFormularioMedico (NumeroVersion, RutaArchivo, Estado)
    VALUES (9999, 'formularios/prueba.pdf', 'Vigente');
    SET @IdVersion = SCOPE_IDENTITY();

    INSERT INTO CuestionarioMedico (IdPaciente, IdVersionFormulario, Respuestas, DNIConfirmacion, FechaCompletado)
    VALUES (@P, @IdVersion, N'{"alergias":"no"}', '99999999', '2029-01-10'),
           (@P, @IdVersion, N'{"alergias":"penicilina"}', '99999999', '2030-01-10');

    IF (SELECT COUNT(*) FROM CuestionarioMedico WHERE IdPaciente = @P AND IdVersionFormulario = @IdVersion) <> 2
        THROW 50999, 'No quedaron las dos versiones.', 1;

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Modificar las respuestas de un cuestionario ya cargado';
SET @Esperado = N'Error 50018';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO VersionFormularioMedico (NumeroVersion, RutaArchivo, Estado)
    VALUES (9999, 'formularios/prueba.pdf', 'Vigente');
    SET @IdVersion = SCOPE_IDENTITY();
    INSERT INTO CuestionarioMedico (IdPaciente, IdVersionFormulario, Respuestas, DNIConfirmacion)
    VALUES (@P, @IdVersion, N'{"alergias":"no"}', '99999999');
    SET @IdCuest = SCOPE_IDENTITY();

    UPDATE CuestionarioMedico SET Respuestas = N'{"alergias":"penicilina"}' WHERE IdCuestionario = @IdCuest;

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Borrar un cuestionario';
SET @Esperado = N'Error 50018';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO VersionFormularioMedico (NumeroVersion, RutaArchivo, Estado)
    VALUES (9999, 'formularios/prueba.pdf', 'Vigente');
    SET @IdVersion = SCOPE_IDENTITY();
    INSERT INTO CuestionarioMedico (IdPaciente, IdVersionFormulario, Respuestas, DNIConfirmacion)
    VALUES (@P, @IdVersion, N'{"alergias":"no"}', '99999999');
    SET @IdCuest = SCOPE_IDENTITY();

    DELETE FROM CuestionarioMedico WHERE IdCuestionario = @IdCuest;

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Cargar la firma de un cuestionario que todavía no la tenía';
SET @Esperado = N'Permitido';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO VersionFormularioMedico (NumeroVersion, RutaArchivo, Estado)
    VALUES (9999, 'formularios/prueba.pdf', 'Vigente');
    SET @IdVersion = SCOPE_IDENTITY();
    INSERT INTO CuestionarioMedico (IdPaciente, IdVersionFormulario, Respuestas, DNIConfirmacion)
    VALUES (@P, @IdVersion, N'{"alergias":"no"}', '99999999');
    SET @IdCuest = SCOPE_IDENTITY();

    UPDATE CuestionarioMedico
    SET FechaFirma = '2030-01-07 10:10', RutaFirma = 'firmas/prueba.png'
    WHERE IdCuestionario = @IdCuest;

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Reemplazar una firma ya cargada';
SET @Esperado = N'Error 50018';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO VersionFormularioMedico (NumeroVersion, RutaArchivo, Estado)
    VALUES (9999, 'formularios/prueba.pdf', 'Vigente');
    SET @IdVersion = SCOPE_IDENTITY();
    INSERT INTO CuestionarioMedico (IdPaciente, IdVersionFormulario, Respuestas, DNIConfirmacion,
                                    FechaFirma, RutaFirma)
    VALUES (@P, @IdVersion, N'{"alergias":"no"}', '99999999', '2030-01-07 10:10', 'firmas/prueba.png');
    SET @IdCuest = SCOPE_IDENTITY();

    UPDATE CuestionarioMedico SET RutaFirma = 'firmas/otra.png' WHERE IdCuestionario = @IdCuest;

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
