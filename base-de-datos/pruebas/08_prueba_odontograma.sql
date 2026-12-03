/*
  Pruebas del odontograma
  -----------------------
  Tablas PiezaDental, OdontogramaMarca, OdontogramaGeneral; vista vw_OdontogramaActual;
  Foto.Origen (estudios recibidos por mail)
  (ver base-de-datos/10_migracion_odontograma.sql)

  Cada prueba corre dentro de una transacción que se deshace (ROLLBACK).
  Mismo formato que 01_prueba_turnos.sql.

  Requisito: que exista el usuario 1. El paciente de prueba lo crea el script.
*/
USE SistemaOdontologico;
SET NOCOUNT ON;
SET QUOTED_IDENTIFIER ON;  -- lo exigen los índices filtrados

DECLARE @R TABLE (
    Nro INT IDENTITY(1,1),
    Prueba NVARCHAR(200),
    Esperado NVARCHAR(100),
    Obtenido NVARCHAR(400),
    Resultado VARCHAR(5)
);
DECLARE @Prueba NVARCHAR(200), @Esperado NVARCHAR(100);
DECLARE @IdMarca INT, @IdPac2 INT, @IdConsulta INT;

EXEC sp_set_session_context 'IdUsuario', 1;

DECLARE @P INT;
DELETE FROM Paciente WHERE DNI = 'PRUEBA-SUITE';  -- por si quedó de una corrida cortada
INSERT INTO Paciente (Nombre, Apellido, DNI) VALUES ('Paciente', 'Prueba', 'PRUEBA-SUITE');
SET @P = SCOPE_IDENTITY();

------------------------------------------------------------------
SET @Prueba = N'El catálogo tiene 52 piezas: 32 permanentes y 20 temporales';
SET @Esperado = N'Permitido';
BEGIN TRY
    IF (SELECT COUNT(*) FROM PiezaDental WHERE Denticion = 'Permanente') <> 32
       OR (SELECT COUNT(*) FROM PiezaDental WHERE Denticion = 'Temporal') <> 20
       OR NOT EXISTS (SELECT 1 FROM PiezaDental WHERE NumeroPieza = 18)
       OR NOT EXISTS (SELECT 1 FROM PiezaDental WHERE NumeroPieza = 85)
       OR EXISTS (SELECT 1 FROM PiezaDental WHERE NumeroPieza IN (19, 56, 10))
        THROW 50999, 'El catalogo de piezas no es el esperado.', 1;

    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Caries en la cara oclusal de la 16: a realizar (rojo) y después realizada (azul)';
SET @Esperado = N'Permitido';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO OdontogramaMarca (IdPaciente, NumeroPieza, Cara, Tipo, IdUsuario)
    VALUES (@P, 16, 'Oclusal', 'Caries', 1);
    SET @IdMarca = SCOPE_IDENTITY();

    IF (SELECT Color FROM vw_OdontogramaActual WHERE IdMarca = @IdMarca) <> 'Rojo'
        THROW 50999, 'La caries a realizar no se ve en rojo.', 1;

    UPDATE OdontogramaMarca
    SET Estado = 'Realizado', FechaRealizado = SYSDATETIME(), IdUsuarioRealizado = 1
    WHERE IdMarca = @IdMarca;

    IF (SELECT Color FROM vw_OdontogramaActual WHERE IdMarca = @IdMarca) <> 'Azul'
        THROW 50999, 'La caries realizada no se ve en azul.', 1;

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Marcar como realizado sin decir cuándo ni quién';
SET @Esperado = N'Error 547';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO OdontogramaMarca (IdPaciente, NumeroPieza, Tipo, IdUsuario)
    VALUES (@P, 36, 'Endodoncia', 1);
    SET @IdMarca = SCOPE_IDENTITY();

    UPDATE OdontogramaMarca SET Estado = 'Realizado' WHERE IdMarca = @IdMarca;

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Marcar una pieza que no existe (19)';
SET @Esperado = N'Error 547';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO OdontogramaMarca (IdPaciente, NumeroPieza, Tipo, IdUsuario)
    VALUES (@P, 19, 'Extraccion', 1);

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Extracción marcada en una sola cara';
SET @Esperado = N'Error 547';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO OdontogramaMarca (IdPaciente, NumeroPieza, Cara, Tipo, IdUsuario)
    VALUES (@P, 48, 'Distal', 'Extraccion', 1);

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Limpieza para toda la boca (sin pieza)';
SET @Esperado = N'Permitido';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO OdontogramaMarca (IdPaciente, Tipo, IdUsuario) VALUES (@P, 'Limpieza', 1);
    SET @IdMarca = SCOPE_IDENTITY();

    IF NOT EXISTS (SELECT 1 FROM vw_OdontogramaActual WHERE IdMarca = @IdMarca AND NumeroPieza IS NULL)
        THROW 50999, 'La limpieza no aparece en el odontograma.', 1;

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Limpieza en una pieza';
SET @Esperado = N'Error 547';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO OdontogramaMarca (IdPaciente, NumeroPieza, Tipo, IdUsuario) VALUES (@P, 11, 'Limpieza', 1);

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Caries sin indicar la pieza';
SET @Esperado = N'Error 547';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO OdontogramaMarca (IdPaciente, Tipo, IdUsuario) VALUES (@P, 'Caries', 1);

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Referencia "Otro" sin decir qué es';
SET @Esperado = N'Error 547';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO OdontogramaMarca (IdPaciente, NumeroPieza, Tipo, IdUsuario) VALUES (@P, 21, 'Otro', 1);

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Dos caries pendientes iguales en la misma cara';
SET @Esperado = N'Error 2601';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO OdontogramaMarca (IdPaciente, NumeroPieza, Cara, Tipo, IdUsuario)
    VALUES (@P, 16, 'Oclusal', 'Caries', 1),
           (@P, 16, 'Oclusal', 'Caries', 1);

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Una caries nueva en una cara que ya tuvo una caries realizada';
SET @Esperado = N'Permitido';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO OdontogramaMarca (IdPaciente, NumeroPieza, Cara, Tipo, IdUsuario,
                                  Estado, FechaRealizado, IdUsuarioRealizado)
    VALUES (@P, 16, 'Oclusal', 'Caries', 1, 'Realizado', '2029-03-01', 1);
    INSERT INTO OdontogramaMarca (IdPaciente, NumeroPieza, Cara, Tipo, IdUsuario)
    VALUES (@P, 16, 'Oclusal', 'Caries', 1);

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Dar de baja una marca cargada por error: sale del odontograma pero queda guardada';
SET @Esperado = N'Permitido';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO OdontogramaMarca (IdPaciente, NumeroPieza, Tipo, IdUsuario) VALUES (@P, 46, 'Extraccion', 1);
    SET @IdMarca = SCOPE_IDENTITY();
    UPDATE OdontogramaMarca SET FechaBaja = SYSDATETIME(), IdUsuarioBaja = 1 WHERE IdMarca = @IdMarca;

    IF EXISTS (SELECT 1 FROM vw_OdontogramaActual WHERE IdMarca = @IdMarca)
       OR NOT EXISTS (SELECT 1 FROM OdontogramaMarca WHERE IdMarca = @IdMarca)
        THROW 50999, 'La baja no funciono como se esperaba.', 1;

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Marca asociada a la consulta de otro paciente';
SET @Esperado = N'Error 547';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Paciente (Nombre, Apellido, DNI) VALUES ('Paciente', 'Prueba', 'PRUEBA-0002');
    SET @IdPac2 = SCOPE_IDENTITY();
    INSERT INTO Consulta (IdPaciente, IdOdontologa, FechaHoraConsulta) VALUES (@IdPac2, 1, '2030-01-07 10:00');
    SET @IdConsulta = SCOPE_IDENTITY();

    INSERT INTO OdontogramaMarca (IdPaciente, NumeroPieza, Tipo, IdConsulta, IdUsuario)
    VALUES (@P, 26, 'Endodoncia', @IdConsulta, 1);

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Datos generales: un único odontograma por paciente';
SET @Esperado = N'Error 2627';  -- 2627 = clave primaria duplicada
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO OdontogramaGeneral (IdPaciente, Ortodoncia, IdUsuarioActualizacion)
    VALUES (@P, N'Brackets superiores', 1);
    UPDATE OdontogramaGeneral SET Corona = N'Pieza 21' WHERE IdPaciente = @P;  -- se actualiza
    INSERT INTO OdontogramaGeneral (IdPaciente, Ortodoncia, IdUsuarioActualizacion)
    VALUES (@P, N'Otro odontograma', 1);                                          -- no se duplica

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
-- Estudios recibidos por mail
------------------------------------------------------------------
SET @Prueba = N'La odontóloga carga una telerradiografía que le mandaron por mail';
SET @Esperado = N'Permitido';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Foto (IdPaciente, IdUsuario, RutaRelativa, TipoEstudio, FechaEstudio, Origen)
    VALUES (@P, 1, 'pacientes/prueba/tele.jpg', 'Telerradiografia', '2029-12-01', 'Mail');

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Estudio con un origen que no existe';
SET @Esperado = N'Error 547';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Foto (IdPaciente, IdUsuario, RutaRelativa, Origen)
    VALUES (@P, 1, 'pacientes/prueba/x.jpg', 'WhatsApp');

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
