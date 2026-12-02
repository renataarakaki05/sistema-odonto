/*
  Migración 02: conflictos de disponibilidad
  ------------------------------------------
  Regla de negocio: cuando cambia la disponibilidad de la odontóloga, el sistema
  detecta los turnos afectados y avisa, pero NO los reprograma ni bloquea el cambio.
  La recepcionista resuelve cada turno a mano (reprogramándolo o cancelándolo).

  Antes de esta migración, TR_Disponibilidad_ProtegerTurnos rechazaba el cambio
  (error 50006). Ahora:

    1. Disponibilidad cambia
       -> TR_Disponibilidad_DetectarConflictos recalcula cada turno futuro reservado
          y marca Turno.TieneConflictoHorario = 1 (o 0 si el conflicto desapareció).
    2. Turno.TieneConflictoHorario pasa de 0 a 1
       -> TR_Turno_NotificarConflicto crea una notificación para recepción.
    3. La recepcionista reprograma o cancela el turno
       -> TR_Turno_ValidarDisponibilidad valida el nuevo horario y apaga la marca.
    4. Turno.TieneConflictoHorario pasa de 1 a 0
       -> TR_Turno_NotificarConflicto marca la notificación como Resuelta.
    Cada cambio de la marca también queda en HistorialTurno.

  Cambios:
    - Notificacion: puede apuntar a un turno (IdTurno) y dirigirse a un rol
      (RolDestino) en lugar de a un usuario puntual.
    - TR_Disponibilidad_ProtegerTurnos se reemplaza por TR_Disponibilidad_DetectarConflictos.
    - TR_Turno_ValidarDisponibilidad solo valida turnos nuevos, reprogramados o
      reactivados. Antes revalidaba en cualquier cambio, y un turno en conflicto
      no hubiera podido registrar la llegada del paciente.
    - TR_Turno_RegistrarHistorial registra "Conflicto detectado" / "Conflicto resuelto".
    - Nuevo TR_Turno_NotificarConflicto.

  Importante: los cambios de disponibilidad que afectan turnos ahora modifican la
  tabla Turno, así que también exigen identificar al usuario:
      EXEC sp_set_session_context 'IdUsuario', <id>;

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
-- 1. Notificacion: puede referirse a un turno y dirigirse a un rol
------------------------------------------------------------------

-- Hay que soltar la UNIQUE y las FK para poder cambiar la nulabilidad.
ALTER TABLE Notificacion DROP CONSTRAINT UQ_Notificacion_Consulta_Tipo;
ALTER TABLE Notificacion DROP CONSTRAINT FK_Notificacion_Consulta;
ALTER TABLE Notificacion DROP CONSTRAINT FK_Notificacion_Usuario;

ALTER TABLE Notificacion ALTER COLUMN IdConsulta INT NULL;
ALTER TABLE Notificacion ALTER COLUMN IdUsuarioDestino INT NULL;
ALTER TABLE Notificacion ADD IdTurno INT NULL, RolDestino VARCHAR(30) NULL;
GO

ALTER TABLE Notificacion ADD CONSTRAINT FK_Notificacion_Consulta
    FOREIGN KEY (IdConsulta) REFERENCES Consulta (IdConsulta);
ALTER TABLE Notificacion ADD CONSTRAINT FK_Notificacion_Usuario
    FOREIGN KEY (IdUsuarioDestino) REFERENCES Usuario (IdUsuario);
ALTER TABLE Notificacion ADD CONSTRAINT FK_Notificacion_Turno
    FOREIGN KEY (IdTurno) REFERENCES Turno (IdTurno);

-- Toda notificación se refiere a algo: una consulta o un turno.
ALTER TABLE Notificacion ADD CONSTRAINT CK_Notificacion_Referencia
    CHECK (IdConsulta IS NOT NULL OR IdTurno IS NOT NULL);

-- Toda notificación tiene destinatario: un usuario o un rol.
ALTER TABLE Notificacion ADD CONSTRAINT CK_Notificacion_Destino
    CHECK (IdUsuarioDestino IS NOT NULL OR RolDestino IS NOT NULL);
ALTER TABLE Notificacion ADD CONSTRAINT CK_Notificacion_RolDestino
    CHECK (RolDestino IN ('Odontologa', 'Recepcionista'));

-- Se conserva la regla anterior (una notificación por consulta y tipo), pero
-- solo para las que tienen consulta: una UNIQUE común trataría todos los NULL
-- como iguales y permitiría una sola notificación de turno por tipo.
CREATE UNIQUE INDEX UX_Notificacion_Consulta_Tipo
    ON Notificacion (IdConsulta, Tipo)
    WHERE IdConsulta IS NOT NULL;

CREATE INDEX IX_Notificacion_Turno
    ON Notificacion (IdTurno)
    WHERE IdTurno IS NOT NULL;
GO

------------------------------------------------------------------
-- 2. Disponibilidad: detectar y marcar en vez de bloquear
------------------------------------------------------------------
DROP TRIGGER TR_Disponibilidad_ProtegerTurnos;
GO

CREATE TRIGGER TR_Disponibilidad_DetectarConflictos
ON Disponibilidad
AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;

    -- Se recalculan los turnos futuros reservados de las odontólogas afectadas.
    -- Los turnos pasados no se tocan: borrar disponibilidades viejas no debe
    -- generar avisos.
    WITH Recalculo AS (
        SELECT
            t.IdTurno,
            CASE
                WHEN NOT EXISTS (
                         -- Sigue dentro de una disponibilidad habilitada...
                         SELECT 1
                         FROM Disponibilidad d
                         WHERE d.IdOdontologa = t.IdOdontologa
                           AND d.Estado = 'Disponible'
                           AND t.FechaHoraInicio >= d.FechaHoraInicio
                           AND t.FechaHoraFin <= d.FechaHoraFin
                     )
                  OR EXISTS (
                         -- ...y no se cruza con un horario bloqueado.
                         SELECT 1
                         FROM Disponibilidad b
                         WHERE b.IdOdontologa = t.IdOdontologa
                           AND b.Estado = 'Bloqueada'
                           AND b.FechaHoraInicio < t.FechaHoraFin
                           AND b.FechaHoraFin > t.FechaHoraInicio
                     )
                THEN CAST(1 AS BIT)
                ELSE CAST(0 AS BIT)
            END AS EnConflicto
        FROM Turno t
        WHERE t.EstadoTurno = 'Reservado'
          AND t.FechaHoraFin > SYSDATETIME()
          AND t.IdOdontologa IN (
              SELECT IdOdontologa FROM inserted
              UNION
              SELECT IdOdontologa FROM deleted
          )
    )
    -- Solo se actualizan los turnos cuya marca cambia. Esto dispara los
    -- triggers de Turno: historial y notificación.
    UPDATE t
    SET TieneConflictoHorario = r.EnConflicto
    FROM Turno t
    INNER JOIN Recalculo r ON r.IdTurno = t.IdTurno
    WHERE t.TieneConflictoHorario <> r.EnConflicto;
END;
GO

------------------------------------------------------------------
-- 3. Turno: validar solo cambios de horario y apagar la marca
------------------------------------------------------------------
CREATE OR ALTER TRIGGER TR_Turno_ValidarDisponibilidad
ON Turno
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    -- Turnos que hay que validar: nuevos, reprogramados, cambiados de
    -- odontóloga o reactivados. Registrar la llegada, confirmar la atención
    -- o marcar un conflicto no vuelve a validar el horario.
    DECLARE @AValidar TABLE (IdTurno INT PRIMARY KEY);

    INSERT INTO @AValidar (IdTurno)
    SELECT i.IdTurno
    FROM inserted i
    LEFT JOIN deleted d ON d.IdTurno = i.IdTurno
    WHERE i.EstadoTurno = 'Reservado'
      AND (
          d.IdTurno IS NULL
          OR d.EstadoTurno <> 'Reservado'
          OR d.IdOdontologa <> i.IdOdontologa
          OR d.FechaHoraInicio <> i.FechaHoraInicio
          OR d.FechaHoraFin <> i.FechaHoraFin
      );

    IF EXISTS (
        SELECT 1
        FROM inserted i
        INNER JOIN @AValidar v ON v.IdTurno = i.IdTurno
        WHERE NOT EXISTS (
              SELECT 1
              FROM Disponibilidad d
              WHERE d.IdOdontologa = i.IdOdontologa
                AND d.Estado = 'Disponible'
                AND i.FechaHoraInicio >= d.FechaHoraInicio
                AND i.FechaHoraFin <= d.FechaHoraFin
                AND NOT EXISTS (
                    SELECT 1
                    FROM Disponibilidad b
                    WHERE b.IdOdontologa = i.IdOdontologa
                      AND b.Estado = 'Bloqueada'
                      AND b.FechaHoraInicio < i.FechaHoraFin
                      AND b.FechaHoraFin > i.FechaHoraInicio
                )
          )
    )
    BEGIN
        THROW 50005,
            'El turno no esta dentro de una disponibilidad habilitada.',
            1;
    END;

    -- Un turno que acaba de pasar la validación, o que se canceló,
    -- ya no está en conflicto.
    UPDATE t
    SET TieneConflictoHorario = 0
    FROM Turno t
    WHERE t.TieneConflictoHorario = 1
      AND (
          t.IdTurno IN (SELECT IdTurno FROM @AValidar)
          OR t.IdTurno IN (SELECT IdTurno FROM inserted WHERE EstadoTurno = 'Cancelado')
      );
END;
GO

------------------------------------------------------------------
-- 4. Turno: avisar cuando aparece o se resuelve un conflicto
------------------------------------------------------------------
CREATE TRIGGER TR_Turno_NotificarConflicto
ON Turno
AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    IF NOT UPDATE(TieneConflictoHorario)
        RETURN;

    -- Conflicto nuevo: aviso a recepción, que es quien reprograma.
    INSERT INTO Notificacion (IdTurno, RolDestino, Tipo, Mensaje)
    SELECT
        i.IdTurno,
        'Recepcionista',
        'ConflictoHorario',
        CONCAT(
            N'El turno de ', p.Nombre, N' ', p.Apellido,
            N' del ', FORMAT(i.FechaHoraInicio, 'dd/MM/yyyy HH:mm'),
            N' quedó fuera de la disponibilidad de la odontóloga. Hay que reprogramarlo o cancelarlo.'
        )
    FROM inserted i
    INNER JOIN deleted d ON d.IdTurno = i.IdTurno
    INNER JOIN Paciente p ON p.IdPaciente = i.IdPaciente
    WHERE i.TieneConflictoHorario = 1
      AND d.TieneConflictoHorario = 0;

    -- Conflicto resuelto (reprogramado, cancelado o la disponibilidad volvió):
    -- se cierran sus avisos abiertos.
    UPDATE n
    SET Estado = 'Resuelta',
        FechaRevision = SYSDATETIME()
    FROM Notificacion n
    INNER JOIN inserted i ON i.IdTurno = n.IdTurno
    INNER JOIN deleted d ON d.IdTurno = i.IdTurno
    WHERE n.Tipo = 'ConflictoHorario'
      AND n.Estado <> 'Resuelta'
      AND i.TieneConflictoHorario = 0
      AND d.TieneConflictoHorario = 1;
END;
GO

------------------------------------------------------------------
-- 5. Historial: registrar la aparición y resolución de conflictos
------------------------------------------------------------------
CREATE OR ALTER TRIGGER TR_Turno_RegistrarHistorial
ON Turno
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @IdUsuarioActual INT =
        TRY_CAST(SESSION_CONTEXT(N'IdUsuario') AS INT);

    IF @IdUsuarioActual IS NULL
    BEGIN
        THROW 50007,
            'No se puede registrar el turno sin identificar al usuario.',
            1;
    END;

    -- Exigir motivo al crear un turno cancelado
    -- o al cambiarlo a Cancelado
    IF EXISTS (
        SELECT 1
        FROM inserted i
        LEFT JOIN deleted d
            ON d.IdTurno = i.IdTurno
        WHERE i.EstadoTurno = 'Cancelado'
          AND (
              d.IdTurno IS NULL
              OR d.EstadoTurno <> 'Cancelado'
          )
          AND (
              i.MotivoCancelacion IS NULL
              OR LTRIM(RTRIM(i.MotivoCancelacion)) = ''
          )
    )
    BEGIN
        THROW 50008,
            'Debe indicar el motivo de la cancelacion del turno.',
            1;
    END;

    -- Registrar creación y modificaciones
    INSERT INTO HistorialTurno (
        IdTurno,
        IdUsuario,
        TipoCambio,
        EstadoAnterior,
        EstadoNuevo,
        FechaHoraInicioAnterior,
        FechaHoraFinAnterior,
        FechaHoraInicioNueva,
        FechaHoraFinNueva,
        Observaciones
    )
    SELECT
        i.IdTurno,
        @IdUsuarioActual,
        CASE
            WHEN d.IdTurno IS NULL
                THEN 'Creacion'
            WHEN d.EstadoTurno <> i.EstadoTurno
                THEN 'Cambio de estado'
            WHEN d.FechaHoraInicio <> i.FechaHoraInicio
              OR d.FechaHoraFin <> i.FechaHoraFin
                THEN 'Cambio de horario'
            WHEN d.TieneConflictoHorario = 0 AND i.TieneConflictoHorario = 1
                THEN 'Conflicto detectado'
            WHEN d.TieneConflictoHorario = 1 AND i.TieneConflictoHorario = 0
                THEN 'Conflicto resuelto'
            ELSE 'Modificacion'
        END,
        d.EstadoTurno,
        i.EstadoTurno,
        d.FechaHoraInicio,
        d.FechaHoraFin,
        i.FechaHoraInicio,
        i.FechaHoraFin,
        CASE
            WHEN i.EstadoTurno = 'Cancelado'
             AND (
                 d.IdTurno IS NULL
                 OR d.EstadoTurno <> 'Cancelado'
             )
                THEN i.MotivoCancelacion
            ELSE i.Observaciones
        END
    FROM inserted i
    LEFT JOIN deleted d
        ON d.IdTurno = i.IdTurno;
END;
GO

COMMIT TRANSACTION;
GO
