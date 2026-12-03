/*
  Pruebas de auditoría de cobros, ficha del paciente, estudios, facturas y cuestionario
  -------------------------------------------------------------------------------------
  Triggers: TR_Cargo_Auditar, TR_Pago_Auditar, TR_PagoCargo_Auditar
  Tabla AntecedentePaciente, Foto.TipoEstudio, factura en Pago,
  vw_TransferenciaSinFactura, cuestionario médico versión 1
  (ver base-de-datos/09_migracion_auditoria_y_ficha.sql)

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
DECLARE @IdCargo INT, @IdPago INT, @IdPagoCargo INT, @IdAnt INT, @IdFoto INT, @IdVersion INT;

EXEC sp_set_session_context 'IdUsuario', 1;

DECLARE @P INT;
DELETE FROM Paciente WHERE DNI = 'PRUEBA-SUITE';  -- por si quedó de una corrida cortada
INSERT INTO Paciente (Nombre, Apellido, DNI, Email) VALUES ('Paciente', 'Prueba', 'PRUEBA-SUITE', 'prueba@ejemplo.com');
SET @P = SCOPE_IDENTITY();

------------------------------------------------------------------
-- Auditoría de cobros
------------------------------------------------------------------
SET @Prueba = N'Registrar un cargo deja el alta en la auditoría, con usuario e importe';
SET @Esperado = N'Permitido';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Cargo (IdPaciente, IdUsuarioCreador, Descripcion, Importe) VALUES (@P, 1, N'Control', 30000);
    SET @IdCargo = SCOPE_IDENTITY();

    IF NOT EXISTS (SELECT 1 FROM Auditoria
                   WHERE Entidad = 'Cargo' AND IdRegistro = @IdCargo AND TipoOperacion = 'Alta'
                     AND IdUsuario = 1 AND ValorAnterior IS NULL
                     AND JSON_VALUE(ValorNuevo, '$.Importe') = '30000.00')
        THROW 50999, 'No quedo el alta del cargo en la auditoria.', 1;

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Anular un cargo queda como "Anulacion", con el estado anterior y el nuevo';
SET @Esperado = N'Permitido';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Cargo (IdPaciente, IdUsuarioCreador, Descripcion, Importe) VALUES (@P, 1, N'Control', 30000);
    SET @IdCargo = SCOPE_IDENTITY();
    UPDATE Cargo SET Estado = 'Anulado', MotivoAnulacion = N'Error de carga' WHERE IdCargo = @IdCargo;

    IF NOT EXISTS (SELECT 1 FROM Auditoria
                   WHERE Entidad = 'Cargo' AND IdRegistro = @IdCargo AND TipoOperacion = 'Anulacion'
                     AND JSON_VALUE(ValorAnterior, '$.Estado') = 'Activo'
                     AND JSON_VALUE(ValorNuevo, '$.Estado') = 'Anulado')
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
SET @Prueba = N'Corregir el importe de un pago guarda el importe anterior';
SET @Esperado = N'Permitido';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Pago (IdPaciente, IdUsuario, Importe, MetodoPago) VALUES (@P, 1, 10000, 'Efectivo');
    SET @IdPago = SCOPE_IDENTITY();
    UPDATE Pago SET Importe = 12000 WHERE IdPago = @IdPago;

    IF NOT EXISTS (SELECT 1 FROM Auditoria
                   WHERE Entidad = 'Pago' AND IdRegistro = @IdPago AND TipoOperacion = 'Modificacion'
                     AND JSON_VALUE(ValorAnterior, '$.Importe') = '10000.00'
                     AND JSON_VALUE(ValorNuevo, '$.Importe') = '12000.00')
        THROW 50999, 'No quedo la modificacion del pago en la auditoria.', 1;

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Aplicar y desaplicar un pago deja el alta y la baja de la aplicación';
SET @Esperado = N'Permitido';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Cargo (IdPaciente, IdUsuarioCreador, Descripcion, Importe) VALUES (@P, 1, N'Control', 30000);
    SET @IdCargo = SCOPE_IDENTITY();
    INSERT INTO Pago (IdPaciente, IdUsuario, Importe, MetodoPago) VALUES (@P, 1, 10000, 'Efectivo');
    SET @IdPago = SCOPE_IDENTITY();
    INSERT INTO PagoCargo (IdPago, IdCargo, ImporteAplicado) VALUES (@IdPago, @IdCargo, 10000);
    SET @IdPagoCargo = SCOPE_IDENTITY();
    DELETE FROM PagoCargo WHERE IdPagoCargo = @IdPagoCargo;

    IF (SELECT COUNT(*) FROM Auditoria
        WHERE Entidad = 'PagoCargo' AND IdRegistro = @IdPagoCargo AND TipoOperacion IN ('Alta', 'Baja')) <> 2
        THROW 50999, 'No quedaron la aplicacion y la desaplicacion en la auditoria.', 1;

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Registrar un cobro sin identificar al usuario';
SET @Esperado = N'Error 50007';
BEGIN TRY
    BEGIN TRANSACTION;
    EXEC sp_set_session_context 'IdUsuario', NULL;
    INSERT INTO Pago (IdPaciente, IdUsuario, Importe, MetodoPago) VALUES (@P, 1, 10000, 'Efectivo');

    ROLLBACK TRANSACTION;
    EXEC sp_set_session_context 'IdUsuario', 1;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    EXEC sp_set_session_context 'IdUsuario', 1;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
-- Factura de ARCA
------------------------------------------------------------------
SET @Prueba = N'Cargar la factura de una transferencia la saca de "sin factura"';
SET @Esperado = N'Permitido';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Pago (IdPaciente, IdUsuario, Importe, MetodoPago) VALUES (@P, 1, 10000, 'Transferencia');
    SET @IdPago = SCOPE_IDENTITY();

    IF NOT EXISTS (SELECT 1 FROM vw_TransferenciaSinFactura WHERE IdPago = @IdPago AND Email = 'prueba@ejemplo.com')
        THROW 50999, 'La transferencia no aparecia como pendiente de factura.', 1;

    UPDATE Pago SET NumeroFactura = '99999-00000001', FechaFactura = '2030-01-07',
                    RutaFactura = 'facturas/prueba.pdf'
    WHERE IdPago = @IdPago;

    IF EXISTS (SELECT 1 FROM vw_TransferenciaSinFactura WHERE IdPago = @IdPago)
        THROW 50999, 'La transferencia facturada sigue como pendiente.', 1;

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Dos pagos con el mismo número de factura';
SET @Esperado = N'Error 2601';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Pago (IdPaciente, IdUsuario, Importe, MetodoPago, NumeroFactura, FechaFactura)
    VALUES (@P, 1, 10000, 'Transferencia', '99999-00000001', '2030-01-07'),
           (@P, 1, 5000,  'Transferencia', '99999-00000001', '2030-01-07');

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Cargar el PDF de una factura sin su número';
SET @Esperado = N'Error 547';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Pago (IdPaciente, IdUsuario, Importe, MetodoPago, RutaFactura)
    VALUES (@P, 1, 10000, 'Transferencia', 'facturas/prueba.pdf');

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
-- Antecedentes permanentes
------------------------------------------------------------------
SET @Prueba = N'Registrar una alergia como alerta y después darla de baja';
SET @Esperado = N'Permitido';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO AntecedentePaciente (IdPaciente, Tipo, Descripcion, EsAlerta, IdUsuario)
    VALUES (@P, 'Alergia', N'Penicilina', 1, 1);
    SET @IdAnt = SCOPE_IDENTITY();

    UPDATE AntecedentePaciente SET FechaBaja = SYSDATETIME(), IdUsuarioBaja = 1 WHERE IdAntecedente = @IdAnt;

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Dar de baja un antecedente sin decir quién';
SET @Esperado = N'Error 547';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO AntecedentePaciente (IdPaciente, Tipo, Descripcion, IdUsuario)
    VALUES (@P, 'Observacion', N'Bruxismo', 1);
    SET @IdAnt = SCOPE_IDENTITY();

    UPDATE AntecedentePaciente SET FechaBaja = SYSDATETIME() WHERE IdAntecedente = @IdAnt;

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Antecedente de un tipo que no existe';
SET @Esperado = N'Error 547';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO AntecedentePaciente (IdPaciente, Tipo, Descripcion, IdUsuario)
    VALUES (@P, 'Varios', N'Prueba', 1);

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
-- Estudios
------------------------------------------------------------------
SET @Prueba = N'Cargar una panorámica con su fecha; sin tipo queda como "Otro"';
SET @Esperado = N'Permitido';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Foto (IdPaciente, IdUsuario, RutaRelativa, TipoEstudio, FechaEstudio)
    VALUES (@P, 1, 'pacientes/prueba/panoramica.jpg', 'Panoramica', '2029-11-20');
    INSERT INTO Foto (IdPaciente, IdUsuario, RutaRelativa)
    VALUES (@P, 1, 'pacientes/prueba/otra.jpg');
    SET @IdFoto = SCOPE_IDENTITY();

    IF (SELECT TipoEstudio FROM Foto WHERE IdFoto = @IdFoto) <> 'Otro'
        THROW 50999, 'La foto sin tipo no quedo como Otro.', 1;

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Estudio de un tipo que no existe';
SET @Esperado = N'Error 547';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO Foto (IdPaciente, IdUsuario, RutaRelativa, TipoEstudio)
    VALUES (@P, 1, 'pacientes/prueba/x.jpg', 'Tomografia3D');

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
-- Cuestionario médico versión 1
------------------------------------------------------------------
SET @Prueba = N'La versión 1 del cuestionario está vigente con sus 9 preguntas y la declaración';
SET @Esperado = N'Permitido';
BEGIN TRY
    SELECT @IdVersion = IdVersionFormulario
    FROM VersionFormularioMedico
    WHERE NumeroVersion = 1 AND Estado = 'Vigente';

    IF @IdVersion IS NULL
        THROW 50999, 'No hay version 1 vigente.', 1;
    IF (SELECT COUNT(*) FROM VersionFormularioMedico v
        CROSS APPLY OPENJSON(v.Definicion, '$.preguntas')
        WHERE v.IdVersionFormulario = @IdVersion) <> 9
        THROW 50999, 'La version 1 no tiene 9 preguntas.', 1;
    IF (SELECT JSON_VALUE(Definicion, '$.declaracion') FROM VersionFormularioMedico
        WHERE IdVersionFormulario = @IdVersion) NOT LIKE N'%Expreso mi consentimiento%'
        THROW 50999, 'La version 1 no tiene la declaracion de consentimiento.', 1;

    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Completar el cuestionario con respuestas que no son JSON';
SET @Esperado = N'Error 547';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO CuestionarioMedico (IdPaciente, IdVersionFormulario, Respuestas, DNIConfirmacion)
    VALUES (@P, @IdVersion, N'alergias: no', 'PRUEBA-SUITE');

    ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, N'Permitido', IIF(@Esperado = N'Permitido', 'OK', 'FALLA'));
END TRY
BEGIN CATCH
    IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
    INSERT @R VALUES (@Prueba, @Esperado, CONCAT(N'Error ', ERROR_NUMBER(), N': ', ERROR_MESSAGE()),
                      IIF(@Esperado = CONCAT(N'Error ', ERROR_NUMBER()), 'OK', 'FALLA'));
END CATCH;

------------------------------------------------------------------
SET @Prueba = N'Completar la versión 1 del cuestionario con su formato de respuestas';
SET @Esperado = N'Permitido';
BEGIN TRY
    BEGIN TRANSACTION;
    INSERT INTO CuestionarioMedico (IdPaciente, IdVersionFormulario, Respuestas, DNIConfirmacion)
    VALUES (@P, @IdVersion, N'{
        "alergiaMedicamentos": {"respuesta": true, "cual": "Penicilina"},
        "tratamientoMedico":   {"respuesta": false},
        "sangradoExcesivo":    {"respuesta": false},
        "afecciones":          {"marcadas": ["Presión alta"]},
        "adiccionDrogas":      {"respuesta": false},
        "medicacionDiaria":    {"respuesta": true, "cual": "Enalapril"},
        "terapiaRadiante":     {"respuesta": false},
        "embarazo":            {"respuesta": false},
        "malaExperiencia":     {"respuesta": false}
    }', 'PRUEBA-SUITE');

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
