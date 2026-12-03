/*
  Migración 06: consultas, referencias entre pacientes y cuestionarios
  --------------------------------------------------------------------
  1. Consulta con odontóloga responsable y turno
     El documento de requisitos pide que cada consulta tenga paciente, fecha y
     odontóloga responsable, y que se relacione con su turno cuando corresponda.
       - IdOdontologa (obligatorio). Las consultas existentes quedan a cargo de
         la odontóloga cargada en el sistema.
       - IdTurno (opcional): un turno tiene como máximo una consulta.
       - Solo un usuario con rol Odontologa puede ser responsable  -> error 50016
       - No se registra una consulta sobre un turno cancelado      -> error 50017

  2. Registros relacionados del mismo paciente
     Una foto o un cargo podían apuntar a la consulta de OTRO paciente, un
     comprobante al pago de otro paciente, y una consulta al turno de otro.
     Se resuelve con claves foráneas compuestas, sin triggers:

         Foto (IdConsulta, IdPaciente)  ->  Consulta (IdConsulta, IdPaciente)

     La FK compuesta exige que exista una consulta con ESE id Y ESE paciente.
     Si IdConsulta es NULL, SQL Server no la controla (la foto es solo del
     paciente), que es justo lo que queremos. Y como es una FK, tampoco deja
     cambiar después el paciente de la consulta si tiene fotos o cargos.
     Para poder apuntar a (IdConsulta, IdPaciente), la tabla referenciada necesita
     una restricción UNIQUE sobre ese par. Un error de FK es el 547.

  3. Versiones del cuestionario médico
     Cada vez que el paciente completa el cuestionario se agrega una fila; las
     anteriores no se modifican ni se borran                       -> error 50018
     Única excepción: cargar la firma (FechaFirma, RutaFirma) si todavía no estaba.

  Además, TR_Usuario_ProtegerRolOdontologa ahora también considera las consultas.

  Todo corre en una sola transacción: si algo falla, no se aplica nada.
*/
USE SistemaOdontologico;
GO
SET XACT_ABORT ON;
SET QUOTED_IDENTIFIER ON;
SET ANSI_NULLS ON;
GO
BEGIN TRANSACTION;
GO

------------------------------------------------------------------
-- 1. Consulta: odontóloga responsable y turno
------------------------------------------------------------------
ALTER TABLE Consulta ADD IdOdontologa INT NULL, IdTurno INT NULL;
GO

-- Las consultas ya cargadas quedan a cargo de la odontóloga del sistema.
UPDATE Consulta
SET IdOdontologa = (SELECT MIN(IdUsuario) FROM Usuario WHERE Rol = 'Odontologa')
WHERE IdOdontologa IS NULL;

IF EXISTS (SELECT 1 FROM Consulta WHERE IdOdontologa IS NULL)
    THROW 50999, 'Hay consultas sin odontologa y no hay ninguna odontologa cargada.', 1;
GO

ALTER TABLE Consulta ALTER COLUMN IdOdontologa INT NOT NULL;

ALTER TABLE Consulta ADD CONSTRAINT FK_Consulta_Odontologa
    FOREIGN KEY (IdOdontologa) REFERENCES Usuario (IdUsuario);
GO

-- Un turno, como mucho una consulta. Índice filtrado: una UNIQUE común
-- permitiría una sola consulta sin turno.
CREATE UNIQUE INDEX UX_Consulta_Turno
    ON Consulta (IdTurno)
    WHERE IdTurno IS NOT NULL;
GO

------------------------------------------------------------------
-- 2. Claves foráneas compuestas: mismo paciente
------------------------------------------------------------------
-- Pares (id, paciente) que se pueden referenciar.
ALTER TABLE Turno    ADD CONSTRAINT UQ_Turno_Paciente    UNIQUE (IdTurno, IdPaciente);
ALTER TABLE Consulta ADD CONSTRAINT UQ_Consulta_Paciente UNIQUE (IdConsulta, IdPaciente);
ALTER TABLE Pago     ADD CONSTRAINT UQ_Pago_Paciente     UNIQUE (IdPago, IdPaciente);
GO

ALTER TABLE Consulta ADD CONSTRAINT FK_Consulta_TurnoMismoPaciente
    FOREIGN KEY (IdTurno, IdPaciente) REFERENCES Turno (IdTurno, IdPaciente);

ALTER TABLE Foto ADD CONSTRAINT FK_Foto_ConsultaMismoPaciente
    FOREIGN KEY (IdConsulta, IdPaciente) REFERENCES Consulta (IdConsulta, IdPaciente);

ALTER TABLE Cargo ADD CONSTRAINT FK_Cargo_ConsultaMismoPaciente
    FOREIGN KEY (IdConsulta, IdPaciente) REFERENCES Consulta (IdConsulta, IdPaciente);

ALTER TABLE ComprobantePago ADD CONSTRAINT FK_Comprobante_PagoMismoPaciente
    FOREIGN KEY (IdPago, IdPaciente) REFERENCES Pago (IdPago, IdPaciente);
GO

------------------------------------------------------------------
-- 1. Reglas de la consulta que no se pueden escribir como FK
------------------------------------------------------------------
CREATE TRIGGER TR_Consulta_Validar
ON Consulta
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    IF EXISTS (
        SELECT 1
        FROM inserted i
        INNER JOIN Usuario u ON u.IdUsuario = i.IdOdontologa
        WHERE u.Rol <> 'Odontologa'
    )
    BEGIN
        THROW 50016,
            'La odontologa responsable de la consulta debe tener rol Odontologa.',
            1;
    END;

    -- Solo se revisa cuando se vincula (o cambia) el turno, para no trabar
    -- la edición de una consulta vieja cuyo turno se canceló después.
    IF EXISTS (
        SELECT 1
        FROM inserted i
        LEFT JOIN deleted d ON d.IdConsulta = i.IdConsulta
        INNER JOIN Turno t ON t.IdTurno = i.IdTurno
        WHERE t.EstadoTurno = 'Cancelado'
          AND (d.IdConsulta IS NULL OR d.IdTurno IS NULL OR d.IdTurno <> i.IdTurno)
    )
    BEGIN
        THROW 50017,
            'No se puede registrar una consulta sobre un turno cancelado.',
            1;
    END;
END;
GO

------------------------------------------------------------------
-- 3. Cuestionario médico: las versiones no se tocan
------------------------------------------------------------------
CREATE TRIGGER TR_CuestionarioMedico_ProtegerVersiones
ON CuestionarioMedico
AFTER UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;

    -- DELETE: hay filas en deleted y ninguna en inserted.
    IF NOT EXISTS (SELECT 1 FROM inserted)
    BEGIN
        THROW 50018,
            'Los cuestionarios medicos no se modifican ni se borran. Cargue una version nueva.',
            1;
    END;

    -- UPDATE: solo se permite completar la firma si todavía no estaba.
    -- EXCEPT compara también los NULL como iguales, así que detecta
    -- cualquier diferencia en las columnas protegidas.
    IF EXISTS (
        SELECT d.IdCuestionario, d.IdPaciente, d.IdVersionFormulario, d.FechaCompletado,
               d.Respuestas, d.Aclaracion, d.DNIConfirmacion
        FROM deleted d
        EXCEPT
        SELECT i.IdCuestionario, i.IdPaciente, i.IdVersionFormulario, i.FechaCompletado,
               i.Respuestas, i.Aclaracion, i.DNIConfirmacion
        FROM inserted i
    )
    OR EXISTS (
        SELECT 1
        FROM inserted i
        INNER JOIN deleted d ON d.IdCuestionario = i.IdCuestionario
        WHERE (d.FechaFirma IS NOT NULL
               AND (i.FechaFirma IS NULL OR i.FechaFirma <> d.FechaFirma))
           OR (d.RutaFirma IS NOT NULL
               AND (i.RutaFirma IS NULL OR i.RutaFirma <> d.RutaFirma))
    )
    BEGIN
        THROW 50018,
            'Los cuestionarios medicos no se modifican ni se borran. Cargue una version nueva.',
            1;
    END;
END;
GO

------------------------------------------------------------------
-- Rol de la odontóloga: también cuentan sus consultas
------------------------------------------------------------------
CREATE OR ALTER TRIGGER TR_Usuario_ProtegerRolOdontologa
ON Usuario
AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    IF NOT UPDATE(Rol)
        RETURN;

    IF EXISTS (
        SELECT 1
        FROM inserted i
        INNER JOIN deleted d ON d.IdUsuario = i.IdUsuario
        WHERE d.Rol = 'Odontologa'
          AND i.Rol <> 'Odontologa'
          AND (
              EXISTS (SELECT 1 FROM Turno t WHERE t.IdOdontologa = i.IdUsuario)
              OR EXISTS (SELECT 1 FROM Turno t WHERE t.IdUsuarioConfirmaConsulta = i.IdUsuario)
              OR EXISTS (SELECT 1 FROM Disponibilidad x WHERE x.IdOdontologa = i.IdUsuario)
              OR EXISTS (SELECT 1 FROM Consulta c WHERE c.IdOdontologa = i.IdUsuario)
          )
    )
    BEGIN
        THROW 50014,
            'No se puede cambiar el rol de una odontologa que tiene turnos, disponibilidad, consultas o atenciones confirmadas.',
            1;
    END;
END;
GO

COMMIT TRANSACTION;
GO
