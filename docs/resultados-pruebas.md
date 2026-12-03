# Resultados de las pruebas de la base

Fecha: 2 de diciembre de 2026
Scripts: [`base-de-datos/pruebas/`](../base-de-datos/pruebas/)

Cada prueba corre dentro de una transacción que se deshace al final, así que la base queda igual. Se verificó comparando la cantidad de filas de las tablas antes y después de correr las pruebas.

**Resumen:** de 49 pruebas, las 45 que prueban lo que los triggers y restricciones dicen hacer dieron **OK**. Las 4 marcadas **[Hueco]** fallan a propósito: son reglas de negocio que la base todavía no controla.

| Fecha | Cambio |
|---|---|
| 2/12/2026 | Primera corrida: 27 OK, 9 huecos |
| 2/12/2026 | Migración 02 (conflictos de disponibilidad): se resolvió el hueco de disponibilidad y se agregaron pruebas. 36 OK, 8 huecos |
| 2/12/2026 | Migración 03 (integridad de pagos): se resolvieron los 4 huecos de pagos y se agregaron pruebas. 45 OK, 4 huecos |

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

## Disponibilidad y conflictos ([02_prueba_disponibilidad.sql](../base-de-datos/pruebas/02_prueba_disponibilidad.sql))

Desde la migración 02, un cambio de disponibilidad que deja turnos afuera **se acepta**: los turnos quedan marcados (`TieneConflictoHorario = 1`) y se crea un aviso para recepción. Nunca se reprograman solos.

| # | Prueba | Esperado | Resultado |
|---|---|---|---|
| 1 | Bloquear un horario con dos turnos: se marcan, se avisa a recepción y queda en el historial | Permitido | ✅ OK |
| 2 | Borrar la disponibilidad de un turno: se marca | Permitido | ✅ OK |
| 3 | Achicar una disponibilidad: se marca solo el turno que quedó afuera | Permitido | ✅ OK |
| 4 | Cambios que no afectan turnos no marcan ni avisan | Permitido | ✅ OK |
| 5 | Un turno cancelado no genera conflicto | Permitido | ✅ OK |
| 6 | Un turno pasado no genera conflicto | Permitido | ✅ OK |
| 7 | Un segundo cambio sobre un turno ya marcado no duplica el aviso | Permitido | ✅ OK |
| 8 | Quitar el bloqueo apaga la marca y resuelve el aviso | Permitido | ✅ OK |
| 9 | Reprogramar un turno en conflicto a un horario libre lo resuelve | Permitido | ✅ OK |
| 10 | Reprogramar un turno en conflicto a otro horario bloqueado | Error 50005 | ✅ OK |
| 11 | Cancelar un turno en conflicto lo resuelve | Permitido | ✅ OK |
| 12 | Registrar la llegada en un turno en conflicto (la marca sigue) | Permitido | ✅ OK |
| 13 | Cambiar la disponibilidad que afecta turnos sin identificar al usuario | Error 50007 | ✅ OK |
| 14 | Dos notificaciones del mismo tipo para una consulta | Error 2601 (índice único) | ✅ OK |
| 15 | Notificación sin consulta ni turno | Error 547 (CHECK) | ✅ OK |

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
| 10 | Anular un cargo que ya tiene pagos aplicados | Error 50010 | ✅ OK |
| 11 | Desaplicar el pago y después anular el cargo (la plata queda libre) | Permitido | ✅ OK |
| 12 | Bajar el importe de un pago por debajo de lo ya aplicado | Error 50002 | ✅ OK |
| 13 | Corregir el importe de un pago sin bajar de lo aplicado | Permitido | ✅ OK |
| 14 | Bajar el importe de un cargo por debajo de lo ya pagado | Error 50003 | ✅ OK |
| 15 | Corregir el importe de un cargo sin bajar de lo pagado | Permitido | ✅ OK |
| 16 | Pasar un pago ya aplicado a otro paciente | Error 50001 | ✅ OK |
| 17 | Pasar un cargo ya pagado a otro paciente | Error 50001 | ✅ OK |
| 18 | Corregir el paciente de un pago que todavía no se aplicó | Permitido | ✅ OK |

Las pruebas 10 a 18 eran huecos antes de la migración 03: `TR_PagoCargo_ValidarAplicacion` solo se dispara cuando cambia `PagoCargo`, así que los cambios hechos después en `Cargo` o en `Pago` no se controlaban. Ahora `TR_Cargo_ProtegerPagosAplicados` y `TR_Pago_ProtegerAplicaciones` aplican las mismas reglas desde el otro lado.

## Conclusión

- Los 8 triggers **funcionan** tal como están escritos.
- ~~Disponibilidad: bloquear o avisar~~ → resuelto en la migración 02 (avisar y marcar).
- ~~Pagos: faltan controles en `Cargo` y `Pago`~~ → resuelto en la migración 03.
- Los huecos que quedan se agrupan en dos temas:
  1. **Roles:** nada verifica que quien atiende o confirma sea una odontóloga.
  2. **Coherencia del turno:** se puede confirmar la atención de un paciente ausente, y la duración de 30 minutos por defecto no existe.
