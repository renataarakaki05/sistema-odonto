/*
  Migración 04: roles y coherencia de los turnos
  ----------------------------------------------
  Cubre los últimos cuatro huecos detectados en las pruebas:

    1. Un turno o una disponibilidad se podían asignar a una recepcionista
       como si fuera la odontóloga.                     -> error 50011
    2. Una recepcionista podía confirmar una atención.  -> error 50012
    3. Se podía confirmar la atención de un paciente Ausente
       (o sin llegada registrada).                      -> CHECK (error 547)
    4. No existía la duración de 30 minutos por defecto. -> procedimiento
       usp_CrearTurno

  Además, para que la regla 1 no se pueda esquivar después, no se permite
  cambiarle el rol a una odontóloga que ya tiene turnos, disponibilidad o
  atenciones confirmadas.                               -> error 50014

  Por qué un procedimiento para la duración y no un trigger:
  FechaHoraFin es obligatoria (NOT NULL). SQL Server rechaza la fila antes de
  que corra un trigger AFTER, así que un trigger nunca llega a completarla.
  usp_CrearTurno calcula el fin a partir de la duración (30 min si no se indica)
  y hace el INSERT; todas las validaciones siguen estando en los triggers.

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
-- 1 y 2. Roles en Turno
------------------------------------------------------------------
CREATE TRIGGER TR_Turno_ValidarRoles
ON Turno
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    -- Solo se revisan las filas donde cambió la persona asignada.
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

    IF EXISTS (
        SELECT 1
        FROM inserted i
        LEFT JOIN deleted d ON d.IdTurno = i.IdTurno
        INNER JOIN Usuario u ON u.IdUsuario = i.IdUsuarioConfirmaConsulta
        WHERE (d.IdTurno IS NULL
               OR d.IdUsuarioConfirmaConsulta IS NULL
               OR d.IdUsuarioConfirmaConsulta <> i.IdUsuarioConfirmaConsulta)
          AND u.Rol <> 'Odontologa'
    )
    BEGIN
        THROW 50012,
            'Solo una odontologa puede confirmar que la atencion se realizo.',
            1;
    END;
END;
GO

-- Que corra antes que los demás triggers de Turno, así el error de rol
-- aparece primero y no queda tapado por otro (por ejemplo, falta de
-- disponibilidad).
EXEC sp_settriggerorder @triggername = 'TR_Turno_ValidarRoles', @order = 'First', @stmttype = 'INSERT';
EXEC sp_settriggerorder @triggername = 'TR_Turno_ValidarRoles', @order = 'First', @stmttype = 'UPDATE';
GO

------------------------------------------------------------------
-- 1. Roles en Disponibilidad
------------------------------------------------------------------
CREATE TRIGGER TR_Disponibilidad_ValidarOdontologa
ON Disponibilidad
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
        THROW 50011,
            'Los turnos y la disponibilidad solo se asignan a usuarios con rol Odontologa.',
            1;
    END;
END;
GO

EXEC sp_settriggerorder @triggername = 'TR_Disponibilidad_ValidarOdontologa', @order = 'First', @stmttype = 'INSERT';
EXEC sp_settriggerorder @triggername = 'TR_Disponibilidad_ValidarOdontologa', @order = 'First', @stmttype = 'UPDATE';
GO

------------------------------------------------------------------
-- 1. No cambiar el rol de una odontóloga que ya tiene actividad
------------------------------------------------------------------
CREATE TRIGGER TR_Usuario_ProtegerRolOdontologa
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
          )
    )
    BEGIN
        THROW 50014,
            'No se puede cambiar el rol de una odontologa que tiene turnos, disponibilidad o atenciones confirmadas.',
            1;
    END;
END;
GO

------------------------------------------------------------------
-- 3. Solo se confirma la atención de un paciente que llegó
------------------------------------------------------------------
-- La llegada (Presente o Tardanza) la registra recepción; la confirmación,
-- la odontóloga. Son pasos separados, pero el segundo necesita el primero.
ALTER TABLE Turno ADD CONSTRAINT CK_Turno_ConfirmacionRequiereLlegada
    CHECK (
        ConsultaRealizada IS NULL
        OR ConsultaRealizada = 0
        OR EstadoAsistencia IN ('Presente', 'Tardanza')
    );
GO

------------------------------------------------------------------
-- 4. Crear turnos con duración por defecto
------------------------------------------------------------------
CREATE PROCEDURE usp_CrearTurno
    @IdPaciente      INT,
    @IdOdontologa    INT,
    @FechaHoraInicio DATETIME2,
    @DuracionMinutos INT = 30,
    @Observaciones   NVARCHAR(1000) = NULL,
    @IdTurno         INT = NULL OUTPUT
AS
BEGIN
    SET NOCOUNT ON;

    IF @DuracionMinutos IS NULL OR @DuracionMinutos <= 0
    BEGIN
        THROW 50015,
            'La duracion del turno debe ser mayor a cero minutos.',
            1;
    END;

    -- Superposición, disponibilidad, roles e historial los controlan
    -- los triggers de Turno.
    INSERT INTO Turno (IdPaciente, IdOdontologa, FechaHoraInicio, FechaHoraFin, Observaciones)
    VALUES (
        @IdPaciente,
        @IdOdontologa,
        @FechaHoraInicio,
        DATEADD(MINUTE, @DuracionMinutos, @FechaHoraInicio),
        @Observaciones
    );

    SET @IdTurno = SCOPE_IDENTITY();
END;
GO

COMMIT TRANSACTION;
GO
