# Resultados de las pruebas de la base

Fecha: 2 de diciembre de 2026
Scripts: [`base-de-datos/pruebas/`](../base-de-datos/pruebas/)

Cada prueba corre dentro de una transacción que se deshace al final, así que la base queda igual. Se verificó comparando la cantidad de filas de las tablas antes y después de correr las pruebas.

**Resumen:** de 36 pruebas, las 27 que prueban lo que los triggers y restricciones dicen hacer dieron **OK**. Las 9 marcadas **[Hueco]** fallan a propósito: son reglas de negocio que la base todavía no controla.

## Cómo correrlas

En SSMS: abrir el script y ejecutarlo (F5). Por consola:

```powershell
sqlcmd -S ".\SQLEXPRESS" -E -C -W -s "|" -f 65001 -i "base-de-datos\pruebas\01_prueba_turnos.sql"
```

## Turnos y asistencia ([01_prueba_turnos.sql](../base-de-datos/pruebas/01_prueba_turnos.sql))

| # | Prueba | Esperado | Resultado |
|---|---|---|---|
| 1 | Turno dentro de la disponibilidad (y queda en el historial) | Permitido | ✅ OK |
| 2 | Turno fuera de la disponibilidad | Error 50005 | ✅ OK |
| 3 | Turno que se cruza con un horario bloqueado | Error 50005 | ✅ OK |
| 4 | Turno superpuesto con otro reservado | Error 50004 | ✅ OK |
| 5 | Turnos contiguos (10:00-10:30 y 10:30-11:00) | Permitido | ✅ OK |
| 6 | Cancelar con motivo libera el horario y queda en el historial | Permitido | ✅ OK |
| 7 | Cancelar sin motivo | Error 50008 | ✅ OK |
| 8 | Reprogramar guarda horario anterior y nuevo | Permitido | ✅ OK |
| 9 | Crear un turno sin identificar al usuario | Error 50007 | ✅ OK |
| 10 | Registrar llegada (Presente) y confirmar la atención | Permitido | ✅ OK |
| 11 | Marcar Presente sin hora de llegada | Error 547 (CHECK) | ✅ OK |
| 12 | Confirmar la atención sin indicar quién confirma | Error 547 (CHECK) | ✅ OK |
| 13 | [Hueco] Confirmar la atención de un paciente marcado Ausente | Rechazo | ❌ Se permite |
| 14 | [Hueco] Una recepcionista confirma la atención | Rechazo | ❌ Se permite |
| 15 | [Hueco] Dar un turno con una recepcionista como odontóloga | Rechazo | ❌ Se permite |
| 16 | [Hueco] Turno sin hora de fin (30 min por defecto) | Permitido | ❌ Error 515 (fin obligatorio) |

## Disponibilidad ([02_prueba_disponibilidad.sql](../base-de-datos/pruebas/02_prueba_disponibilidad.sql))

| # | Prueba | Esperado | Resultado |
|---|---|---|---|
| 1 | Borrar una disponibilidad que tiene un turno reservado | Error 50006 | ✅ OK |
| 2 | Bloquear un horario que pisa un turno reservado | Error 50006 | ✅ OK |
| 3 | Achicar una disponibilidad dejando afuera un turno | Error 50006 | ✅ OK |
| 4 | Achicar una disponibilidad sin afectar turnos | Permitido | ✅ OK |
| 5 | Bloquear un horario libre | Permitido | ✅ OK |
| 6 | Borrar una disponibilidad cuyo único turno está cancelado | Permitido | ✅ OK |
| 7 | [Hueco] Bloquear un horario con turno: se permite y el turno queda marcado en conflicto | Permitido | ❌ Error 50006 |

La prueba 7 refleja lo que pide el documento de requisitos (avisar, no bloquear). El trigger hace lo contrario, a propósito; hay que decidir cuál de los dos comportamientos queremos.

## Cargos y pagos ([03_prueba_pagos.sql](../base-de-datos/pruebas/03_prueba_pagos.sql))

| # | Prueba | Esperado | Resultado |
|---|---|---|---|
| 1 | Pago parcial: el cargo queda con saldo pendiente | Permitido | ✅ OK |
| 2 | Dos pagos parciales que completan el cargo | Permitido | ✅ OK |
| 3 | Un pago repartido entre dos cargos | Permitido | ✅ OK |
| 4 | Aplicar el pago de un paciente al cargo de otro | Error 50001 | ✅ OK |
| 5 | Aplicar un pago a un cargo anulado | Error 50009 | ✅ OK |
| 6 | Aplicar más plata de la que tiene el pago | Error 50002 | ✅ OK |
| 7 | Aplicar a un cargo más de lo que vale | Error 50003 | ✅ OK |
| 8 | Aplicar dos veces el mismo pago al mismo cargo | Error 2627 (UNIQUE) | ✅ OK |
| 9 | Pago con importe cero | Error 547 (CHECK) | ✅ OK |
| 10 | [Hueco] Anular un cargo que ya tiene pagos aplicados | Rechazo | ❌ Se permite |
| 11 | [Hueco] Bajar el importe de un pago por debajo de lo ya aplicado | Rechazo | ❌ Se permite |
| 12 | [Hueco] Bajar el importe de un cargo por debajo de lo ya pagado | Rechazo | ❌ Se permite |
| 13 | [Hueco] Pasar un pago ya aplicado a otro paciente | Rechazo | ❌ Se permite |

Los huecos 10 a 13 tienen la misma causa: `TR_PagoCargo_ValidarAplicacion` solo se dispara cuando cambia `PagoCargo`. Si el cambio se hace en `Cargo` o en `Pago`, nadie vuelve a controlar las mismas reglas.

## Conclusión

- Los 5 triggers **funcionan** tal como están escritos.
- Los huecos se agrupan en cuatro temas:
  1. **Disponibilidad:** decidir si se bloquea (como hoy) o se avisa (como pide el documento).
  2. **Roles:** nada verifica que quien atiende o confirma sea una odontóloga.
  3. **Coherencia del turno:** no se puede confirmar la atención de un ausente, y la duración de 30 minutos por defecto no existe.
  4. **Pagos:** faltan controles en `Cargo` y `Pago` equivalentes a los de `PagoCargo`.
