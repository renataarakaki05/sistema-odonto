/*
  Migración 07: rol con permisos mínimos para la aplicación
  ---------------------------------------------------------
  Hasta ahora todo se hace con un usuario administrador, que puede borrar
  tablas, desactivar triggers o vaciar el historial. La aplicación no necesita
  nada de eso: si alguien encontrara un error en ella (por ejemplo, una
  inyección SQL), el daño queda limitado a lo que este rol permite.

  rol_aplicacion puede:
    - leer, insertar y modificar en todas las tablas y vistas;
    - ejecutar los procedimientos (usp_CrearTurno);
    - borrar SOLO donde borrar es parte del uso normal:
        Disponibilidad  (sacar un horario cargado)
        PagoCargo       (desaplicar un pago, antes de anular un cargo)

  rol_aplicacion NO puede:
    - borrar en el resto de las tablas: los registros se anulan o cancelan;
    - escribir a mano el historial de turnos (lo escriben los triggers);
    - modificar la auditoría: solo se agregan filas;
    - crear, cambiar o borrar tablas, triggers ni procedimientos.

  ¿Por qué los triggers siguen pudiendo escribir en HistorialTurno?
  Porque el trigger y la tabla tienen el mismo dueño (dbo): SQL Server no vuelve
  a revisar permisos dentro de esa cadena ("ownership chaining"). Lo mismo
  pasa con usp_CrearTurno, que inserta en Turno.

  El usuario de la aplicación se agrega al rol con
  mantenimiento/crear_usuario_aplicacion.sql, cuando exista la cuenta con la
  que va a correr la aplicación.
*/
USE SistemaOdontologico;
GO
SET XACT_ABORT ON;
GO
BEGIN TRANSACTION;
GO

CREATE ROLE rol_aplicacion;
GO

GRANT SELECT, INSERT, UPDATE ON SCHEMA::dbo TO rol_aplicacion;
GRANT EXECUTE ON SCHEMA::dbo TO rol_aplicacion;

GRANT DELETE ON dbo.Disponibilidad TO rol_aplicacion;
GRANT DELETE ON dbo.PagoCargo      TO rol_aplicacion;

-- DENY le gana a cualquier GRANT, también al del esquema.
DENY INSERT, UPDATE ON dbo.HistorialTurno TO rol_aplicacion;
DENY UPDATE         ON dbo.Auditoria      TO rol_aplicacion;
GO

COMMIT TRANSACTION;
GO
