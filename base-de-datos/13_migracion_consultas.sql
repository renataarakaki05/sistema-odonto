/*
  Migración 13: consultas como historia clínica
  ---------------------------------------------
  Decisiones del cliente (2026-12-03):
    - Lo escrito en una consulta se corrige solo el mismo día en que se registró.
      Después queda fijo y se le agregan aclaraciones con fecha y autora, como en
      una historia clínica en papel.
    - La odontóloga anota qué hizo; el cargo lo genera recepción desde la
      consulta (o indica que no se cobra, por ejemplo si lo cubre la obra social).

  Cambios:
    Consulta.IdUsuarioRegistro   quién la escribió (puede ser recepción, por
                                 ejemplo dictada; la responsable es IdOdontologa).
    Consulta.FechaHoraRegistro   cuándo se escribió. De acá sale "el mismo día":
                                 una consulta de ayer anotada hoy se puede
                                 corregir hoy.
    Consulta.SinCargo            1 si recepción decidió no cobrarla.
    Consulta.MotivoSinCargo      obligatorio en ese caso ("Cubre OSDE").
    ConsultaAclaracion           agregados posteriores: no se editan ni borran.
    Procedimiento                la aplicación puede borrar trabajos (para
                                 corregir el mismo día).

  Reglas nuevas:
    50023  no se cambia el contenido clínico de una consulta de un día anterior.
    50024  no se agregan, cambian ni quitan trabajos de una consulta de un día
           anterior.
    SinCargo/MotivoSinCargo se pueden cambiar siempre: es administrativo.

  Nota para Azure: "hoy" sale de SYSDATETIME(), que en Azure SQL es UTC.
  Está en la lista de pendientes de docs/operacion.md.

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

ALTER TABLE Consulta ADD
    IdUsuarioRegistro INT NULL,
    FechaHoraRegistro DATETIME2 NULL,
    SinCargo BIT NOT NULL CONSTRAINT DF_Consulta_SinCargo DEFAULT 0,
    MotivoSinCargo NVARCHAR(200) NULL;
GO

-- Las consultas anteriores (si las hay) quedan a nombre de su odontóloga.
UPDATE Consulta
SET IdUsuarioRegistro = IdOdontologa,
    FechaHoraRegistro = FechaHoraConsulta
WHERE IdUsuarioRegistro IS NULL;
GO

ALTER TABLE Consulta ALTER COLUMN IdUsuarioRegistro INT NOT NULL;
ALTER TABLE Consulta ALTER COLUMN FechaHoraRegistro DATETIME2 NOT NULL;
GO

ALTER TABLE Consulta ADD
    CONSTRAINT DF_Consulta_FechaHoraRegistro DEFAULT SYSDATETIME() FOR FechaHoraRegistro,
    -- La usuaria que la API declara en cada conexión (como la auditoría).
    CONSTRAINT DF_Consulta_UsuarioRegistro DEFAULT CAST(SESSION_CONTEXT(N'IdUsuario') AS INT) FOR IdUsuarioRegistro,
    CONSTRAINT FK_Consulta_UsuarioRegistro FOREIGN KEY (IdUsuarioRegistro) REFERENCES Usuario (IdUsuario),
    -- El IS NOT NULL hace falta: con NULL, LEN(...) > 0 da "desconocido" y se acepta.
    CONSTRAINT CK_Consulta_SinCargo CHECK (
        (SinCargo = 0 AND MotivoSinCargo IS NULL)
        OR (SinCargo = 1 AND MotivoSinCargo IS NOT NULL AND LEN(LTRIM(RTRIM(MotivoSinCargo))) > 0));
GO

CREATE TABLE ConsultaAclaracion (
    IdAclaracion INT IDENTITY(1,1) NOT NULL PRIMARY KEY,
    IdConsulta   INT NOT NULL CONSTRAINT FK_ConsultaAclaracion_Consulta REFERENCES Consulta (IdConsulta),
    IdUsuario    INT NOT NULL CONSTRAINT FK_ConsultaAclaracion_Usuario REFERENCES Usuario (IdUsuario),
    FechaHora    DATETIME2 NOT NULL CONSTRAINT DF_ConsultaAclaracion_FechaHora DEFAULT SYSDATETIME(),
    Texto        NVARCHAR(1000) NOT NULL,
    CONSTRAINT CK_ConsultaAclaracion_Texto CHECK (LEN(LTRIM(RTRIM(Texto))) > 0)
);
GO

CREATE INDEX IX_ConsultaAclaracion_Consulta ON ConsultaAclaracion (IdConsulta);
CREATE INDEX IX_Consulta_Paciente_Fecha ON Consulta (IdPaciente, FechaHoraConsulta DESC);
GO

-- Las aclaraciones son definitivas (DELETE ya no está concedido en el esquema).
DENY UPDATE ON ConsultaAclaracion TO rol_aplicacion;
-- Corregir los trabajos el mismo día implica poder quitarlos; el trigger de abajo
-- impide hacerlo después.
GRANT DELETE ON Procedimiento TO rol_aplicacion;
GO

CREATE TRIGGER TR_Consulta_ProtegerHistoria
ON Consulta
AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    -- EXCEPT compara NULL con NULL como iguales: solo cuenta lo que cambió de verdad.
    IF EXISTS (
        SELECT 1
        FROM inserted i
        INNER JOIN deleted d ON d.IdConsulta = i.IdConsulta
        WHERE CAST(d.FechaHoraRegistro AS DATE) < CAST(SYSDATETIME() AS DATE)
          AND EXISTS (
              SELECT i.IdPaciente, i.FechaHoraConsulta, i.Motivo, i.Observaciones, i.EvolucionClinica,
                     i.FechaProximoControl, i.ObservacionesProximoControl, i.IdOdontologa, i.IdTurno,
                     i.IdUsuarioRegistro, i.FechaHoraRegistro
              EXCEPT
              SELECT d.IdPaciente, d.FechaHoraConsulta, d.Motivo, d.Observaciones, d.EvolucionClinica,
                     d.FechaProximoControl, d.ObservacionesProximoControl, d.IdOdontologa, d.IdTurno,
                     d.IdUsuarioRegistro, d.FechaHoraRegistro)
    )
    BEGIN
        THROW 50023,
            'La consulta es de un día anterior: no se modifica. Agregue una aclaración.',
            1;
    END;
END;
GO

CREATE TRIGGER TR_Procedimiento_ProtegerHistoria
ON Procedimiento
AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;

    IF EXISTS (
        SELECT 1
        FROM (SELECT IdConsulta FROM inserted UNION SELECT IdConsulta FROM deleted) p
        INNER JOIN Consulta c ON c.IdConsulta = p.IdConsulta
        WHERE CAST(c.FechaHoraRegistro AS DATE) < CAST(SYSDATETIME() AS DATE)
    )
    BEGIN
        THROW 50024,
            'La consulta es de un día anterior: sus trabajos no se modifican. Agregue una aclaración.',
            1;
    END;
END;
GO

COMMIT;
GO
