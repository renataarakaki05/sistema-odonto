/*
  Pruebas de la historia clínica (migración 13)
  ---------------------------------------------
  TR_Consulta_ProtegerHistoria (50023), TR_Procedimiento_ProtegerHistoria (50024),
  CK_Consulta_SinCargo, ConsultaAclaracion y el valor por defecto de
  IdUsuarioRegistro (la usuaria de la sesión).

  "Un día anterior" se simula registrando la consulta con FechaHoraRegistro de
  ayer: el trigger mira cuándo se escribió, no cuándo fue la atención.

  Cada prueba corre dentro de una transacción que se deshace (ROLLBACK).
  Mismo formato que 03_prueba_pagos.sql. Requisito: que exista el usuario 1
  con rol Odontologa.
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
DECLARE @IdConsulta INT;
DECLARE @Ayer DATETIME2 = DATEADD(DAY, -1, SYSDATETIME());

EXEC sp_set_session_context 'IdUsuario', 1;

DECLARE @P INT;
DELETE FROM Paciente WHERE DNI = 'PRUEBA-HISTORIA';
INSERT INTO Paciente (Nombre, Apellido, DNI) VALUES ('Paciente', 'Prueba', 'PRUEBA-HISTORIA');
SET @P = SCOPE_IDENTITY();

-- Usuario sin login dentro de rol_aplicacion, como en 06_prueba_permisos.sql.
IF USER_ID('app_prueba_historia') IS NOT NULL DROP USER app_prueba_historia;  -- por si quedó de una corrida cortada
CREATE USER app_prueba_historia WITHOUT LOGIN;
ALTER ROLE rol_aplicacion ADD MEMBER app_prueba_historia;

------------------------------------------------------------------
SET @Prueba = N'Sin indicar quién la escribe, queda la usuaria de la sesión';
SET @Esperado = N'Permitido';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Consulta (IdPaciente, IdOdontologa, FechaHoraConsulta) VALUES (@P, 1, SYSDATETIME());
    SET @IdConsulta = SCOPE_IDENTITY();

    IF NOT EXISTS (SELECT 1 FROM Consulta WHERE IdConsulta = @IdConsulta AND IdUsuarioRegistro = 1
                   AND CAST(FechaHoraRegistro AS DATE) = CAST(SYSDATETIME() AS DATE))
        THROW 50999, 'No se completaron la usuaria o la fecha de registro.', 1;

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Corregir el mismo día la evolución y los trabajos';
SET @Esperado = N'Permitido';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Consulta (IdPaciente, IdOdontologa, FechaHoraConsulta, EvolucionClinica) VALUES (@P, 1, SYSDATETIME(), N'Borrador');
    SET @IdConsulta = SCOPE_IDENTITY();
    INSERT INTO Procedimiento (IdConsulta, Descripcion) VALUES (@IdConsulta, N'Cambio de arco');

    UPDATE Consulta SET EvolucionClinica = N'Arco 0.016 NiTi superior' WHERE IdConsulta = @IdConsulta;
    DELETE FROM Procedimiento WHERE IdConsulta = @IdConsulta;
    INSERT INTO Procedimiento (IdConsulta, Descripcion) VALUES (@IdConsulta, N'Cambio de arco superior');

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Cambiar la evolución de una consulta escrita ayer';
SET @Esperado = N'Error 50023';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Consulta (IdPaciente, IdOdontologa, FechaHoraConsulta, FechaHoraRegistro, EvolucionClinica)
    VALUES (@P, 1, @Ayer, @Ayer, N'Original');
    SET @IdConsulta = SCOPE_IDENTITY();

    UPDATE Consulta SET EvolucionClinica = N'Cambiada' WHERE IdConsulta = @IdConsulta;

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Completar al otro día un dato que había quedado vacío';
SET @Esperado = N'Error 50023';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Consulta (IdPaciente, IdOdontologa, FechaHoraConsulta, FechaHoraRegistro)
    VALUES (@P, 1, @Ayer, @Ayer);
    SET @IdConsulta = SCOPE_IDENTITY();

    UPDATE Consulta SET ObservacionesProximoControl = N'Agregado después' WHERE IdConsulta = @IdConsulta;

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Una consulta de ayer se puede marcar "no se cobra" (es administrativo)';
SET @Esperado = N'Permitido';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Consulta (IdPaciente, IdOdontologa, FechaHoraConsulta, FechaHoraRegistro)
    VALUES (@P, 1, @Ayer, @Ayer);
    SET @IdConsulta = SCOPE_IDENTITY();

    UPDATE Consulta SET SinCargo = 1, MotivoSinCargo = N'Cubre OSDE' WHERE IdConsulta = @IdConsulta;

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'"No se cobra" sin motivo';
SET @Esperado = N'Error 547';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Consulta (IdPaciente, IdOdontologa, FechaHoraConsulta, SinCargo) VALUES (@P, 1, SYSDATETIME(), 1);

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Agregar un trabajo a una consulta de ayer';
SET @Esperado = N'Error 50024';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Consulta (IdPaciente, IdOdontologa, FechaHoraConsulta, FechaHoraRegistro)
    VALUES (@P, 1, @Ayer, @Ayer);
    SET @IdConsulta = SCOPE_IDENTITY();

    INSERT INTO Procedimiento (IdConsulta, Descripcion) VALUES (@IdConsulta, N'Agregado después');

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Aclaración sobre una consulta de ayer';
SET @Esperado = N'Permitido';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Consulta (IdPaciente, IdOdontologa, FechaHoraConsulta, FechaHoraRegistro)
    VALUES (@P, 1, @Ayer, @Ayer);
    SET @IdConsulta = SCOPE_IDENTITY();

    INSERT INTO ConsultaAclaracion (IdConsulta, IdUsuario, Texto) VALUES (@IdConsulta, 1, N'El arco era 0.018');

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Aclaración vacía';
SET @Esperado = N'Error 547';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO ConsultaAclaracion (IdConsulta, IdUsuario, Texto) VALUES (1, 1, N'   ');

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
-- Como rol_aplicacion: las aclaraciones no se editan ni se borran; los trabajos sí se quitan.
SET @Prueba = N'La aplicación no puede editar una aclaración';
SET @Esperado = N'Error 229';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO ConsultaAclaracion (IdConsulta, IdUsuario, Texto) VALUES (1, 1, N'Original');
    EXECUTE AS USER = N'app_prueba_historia';
    UPDATE ConsultaAclaracion SET Texto = N'Cambiada' WHERE IdConsulta = 1;
    REVERT;

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    IF USER_NAME() = N'app_prueba_historia' REVERT;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'La aplicación no puede borrar una aclaración';
SET @Esperado = N'Error 229';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO ConsultaAclaracion (IdConsulta, IdUsuario, Texto) VALUES (1, 1, N'Original');
    EXECUTE AS USER = N'app_prueba_historia';
    DELETE FROM ConsultaAclaracion WHERE IdConsulta = 1;
    REVERT;

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    IF USER_NAME() = N'app_prueba_historia' REVERT;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'La aplicación puede quitar un trabajo el mismo día';
SET @Esperado = N'Permitido';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Consulta (IdPaciente, IdOdontologa, FechaHoraConsulta) VALUES (@P, 1, SYSDATETIME());
    SET @IdConsulta = SCOPE_IDENTITY();
    INSERT INTO Procedimiento (IdConsulta, Descripcion) VALUES (@IdConsulta, N'Cargado de más');
    EXECUTE AS USER = N'app_prueba_historia';
    DELETE FROM Procedimiento WHERE IdConsulta = @IdConsulta;
    REVERT;

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    IF USER_NAME() = N'app_prueba_historia' REVERT;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
EXEC sp_set_session_context 'IdUsuario', NULL;

DROP USER app_prueba_historia;
DELETE FROM Paciente WHERE IdPaciente = @P;

SELECT Nro, Resultado, Prueba, Esperado, Obtenido FROM @R ORDER BY Nro;
