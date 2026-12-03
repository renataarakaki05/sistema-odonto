/*
  Migración 08: reglas de turnos según las respuestas del consultorio
  -------------------------------------------------------------------
  1. Sobreturnos
     El consultorio da sobreturnos (dos pacientes a la misma hora) y lo exige.
     Decisión: se permiten solo si el turno se marca como sobreturno
     (Turno.EsSobreturno = 1). Dos turnos comunes que se pisan siguen siendo
     un error (50004): así no se superponen turnos por equivocación.
     Los sobreturnos no ocupan el horario: un turno común puede caer en el
     mismo horario que un sobreturno. Igual tienen que estar dentro de la
     disponibilidad de la odontóloga (50005).

  2. Sin turnos nuevos con deuda vencida
     "No se le da un turno hasta que cancele la deuda."
     Decisión: se bloquea solo con deuda VENCIDA (más de 3 días, el mismo plazo
     de vw_AlertaDeuda), para poder dar el próximo control mientras se confirma
     una transferencia del día.                                       -> error 50019
     Se controla al dar un turno nuevo, al reactivar uno cancelado o al
     cambiarle el paciente. Reprogramar o registrar la llegada de un turno que
     ya existía no se bloquea.

  3. La recepcionista también puede confirmar la atención
     "Ambas pueden hacer todo." Se quita el error 50012 de TR_Turno_ValidarRoles.
     Sigue valiendo que la atención solo se confirma si el paciente llegó
     (CK_Turno_ConfirmacionRequiereLlegada), y que el turno se asigna a una
     odontóloga (50011).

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
-- 1. Sobreturnos
------------------------------------------------------------------
ALTER TABLE Turno ADD EsSobreturno BIT NOT NULL
    CONSTRAINT DF_Turno_EsSobreturno DEFAULT 0;
GO

CREATE OR ALTER TRIGGER TR_Turno_EvitarSuperposicion
ON Turno
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    -- Solo chocan dos turnos comunes. Un sobreturno puede compartir horario.
    IF EXISTS (
        SELECT 1
        FROM inserted i
        INNER JOIN Turno t
            ON t.IdOdontologa = i.IdOdontologa
            AND t.IdTurno <> i.IdTurno
            AND t.EstadoTurno = 'Reservado'
            AND i.EstadoTurno = 'Reservado'
            AND t.EsSobreturno = 0
            AND i.EsSobreturno = 0
            AND i.FechaHoraInicio < t.FechaHoraFin
            AND i.FechaHoraFin > t.FechaHoraInicio
    )
    BEGIN
        THROW 50004,
            'La odontologa ya tiene un turno reservado en ese horario. Si es un sobreturno, hay que marcarlo como tal.',
            1;
    END;
END;
GO

CREATE OR ALTER PROCEDURE usp_CrearTurno
    @IdPaciente      INT,
    @IdOdontologa    INT,
    @FechaHoraInicio DATETIME2,
    @DuracionMinutos INT = 30,
    @Observaciones   NVARCHAR(1000) = NULL,
    @IdTurno         INT = NULL OUTPUT,
    @EsSobreturno    BIT = 0
AS
BEGIN
    SET NOCOUNT ON;

    IF @DuracionMinutos IS NULL OR @DuracionMinutos <= 0
    BEGIN
        THROW 50015,
            'La duracion del turno debe ser mayor a cero minutos.',
            1;
    END;

    -- Superposición, disponibilidad, deuda, roles e historial los controlan
    -- los triggers de Turno.
    INSERT INTO Turno (IdPaciente, IdOdontologa, FechaHoraInicio, FechaHoraFin, Observaciones, EsSobreturno)
    VALUES (
        @IdPaciente,
        @IdOdontologa,
        @FechaHoraInicio,
        DATEADD(MINUTE, @DuracionMinutos, @FechaHoraInicio),
        @Observaciones,
        ISNULL(@EsSobreturno, 0)
    );

    SET @IdTurno = SCOPE_IDENTITY();
END;
GO

------------------------------------------------------------------
-- 2. Sin turnos nuevos con deuda vencida
------------------------------------------------------------------
CREATE TRIGGER TR_Turno_ValidarDeuda
ON Turno
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    IF EXISTS (
        SELECT 1
        FROM inserted i
        LEFT JOIN deleted d ON d.IdTurno = i.IdTurno
        INNER JOIN vw_AlertaDeuda a ON a.IdPaciente = i.IdPaciente
        WHERE i.EstadoTurno = 'Reservado'
          AND (
              d.IdTurno IS NULL                   -- turno nuevo
              OR d.EstadoTurno <> 'Reservado'     -- turno cancelado que se reactiva
              OR d.IdPaciente <> i.IdPaciente     -- turno que pasa a otro paciente
          )
    )
    BEGIN
        THROW 50019,
            'El paciente tiene una deuda vencida. No se le puede dar un turno hasta que la cancele.',
            1;
    END;
END;
GO

------------------------------------------------------------------
-- 3. Cualquiera de las dos confirma la atención
------------------------------------------------------------------
CREATE OR ALTER TRIGGER TR_Turno_ValidarRoles
ON Turno
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    -- Solo se revisan las filas donde cambió la persona asignada.
    -- (Desde la migración 08, la atención la puede confirmar cualquier usuario.)
    IF EXISTS (
        SELECT 1
        FROM inserted i
        LEFT JOIN deleted d ON d.IdTurno = i.IdTurno
        INNER JOIN Usuario u ON u.IdUsuario = i.IdOdontologa
        WHERE (d.IdTurno IS NULL OR d.IdOdontologa <> i.IdOdontologa)
          AND u.Rol <> 'Odontologa'
    )
    BEGIN
        THROW 50011,
            'Los turnos y la disponibilidad solo se asignan a usuarios con rol Odontologa.',
            1;
    END;
END;
GO

-- ALTER TRIGGER borra el orden "First": hay que volver a fijarlo.
EXEC sp_settriggerorder @triggername = N'dbo.TR_Turno_ValidarRoles', @order = N'First', @stmttype = N'INSERT';
EXEC sp_settriggerorder @triggername = N'dbo.TR_Turno_ValidarRoles', @order = N'First', @stmttype = N'UPDATE';
GO

COMMIT TRANSACTION;
GO
