# Resultados de las pruebas de la base

Fecha: 3 de diciembre de 2026
Scripts: [`base-de-datos/pruebas/`](../base-de-datos/pruebas/)

Cada prueba corre dentro de una transacción que se deshace al final, así que la base queda igual. Se verificó comparando la cantidad de filas de las tablas antes y después de correr las pruebas.

**Resumen:** las 178 pruebas dan **OK**.

Desde la migración 08, las pruebas no usan ningún paciente real: cada script crea su propio paciente de prueba (`PRUEBA-SUITE`) al empezar y lo borra al terminar. Antes usaban el paciente 1, que en una base con datos reales es una persona de verdad (y con deuda vencida ya no podría recibir turnos). Ya no quedan huecos abiertos de los que se detectaron en la auditoría inicial.

| Fecha | Cambio |
|---|---|
| 2/12/2026 | Primera corrida: 27 OK, 9 huecos |
| 2/12/2026 | Migración 02 (conflictos de disponibilidad): se resolvió el hueco de disponibilidad y se agregaron pruebas. 36 OK, 8 huecos |
| 2/12/2026 | Migración 03 (integridad de pagos): se resolvieron los 4 huecos de pagos y se agregaron pruebas. 45 OK, 4 huecos |
| 2/12/2026 | Migración 04 (roles y turnos): se resolvieron los últimos 4 huecos y se agregaron pruebas. 58 OK, 0 huecos |
| 2/12/2026 | Migración 05 (vistas de saldos y alertas de deuda): 9 pruebas nuevas. 67 OK |
| 2/12/2026 | Migración 06 (consultas, mismo paciente, cuestionarios): 18 pruebas nuevas. 85 OK |
| 2/12/2026 | Migración 07 (rol de la aplicación con permisos mínimos): 14 pruebas nuevas. 99 OK |
| 2/12/2026 | Migración 08 (respuestas del consultorio: sobreturnos, deuda vencida, confirmación): 8 pruebas nuevas y la 16 de turnos pasa a "Permitido". 107 OK |
| 2/12/2026 | Migración 09 (auditoría de cobros, antecedentes, estudios, facturas, cuestionario v1): 16 pruebas nuevas. 123 OK |
| 2/12/2026 | Migración 10 (odontograma y estudios recibidos por mail): 16 pruebas nuevas. 139 OK |
| 3/12/2026 | Migraciones 11 a 14 (anulación de pagos, historia clínica, ingreso sin código): suites 09 y 10. 160 OK |
| 3/12/2026 | Migración 15 (obras sociales, planes y listas de valores): 18 pruebas nuevas. 178 OK |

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
| 13 | Confirmar la atención de un paciente marcado Ausente | Error 547 (CHECK) | ✅ OK |
| 14 | Confirmar la atención sin registrar antes la llegada | Error 547 (CHECK) | ✅ OK |
| 15 | Confirmar la atención de un paciente que llegó tarde | Permitido | ✅ OK |
| 16 | Una recepcionista confirma la atención (hasta la migración 07 daba Error 50012) | Permitido | ✅ OK |
| 17 | La recepcionista registra la llegada y la odontóloga confirma | Permitido | ✅ OK |
| 18 | Dar un turno con una recepcionista como odontóloga | Error 50011 | ✅ OK |
| 19 | Cargar disponibilidad a nombre de una recepcionista | Error 50011 | ✅ OK |
| 20 | Cambiar el rol de una odontóloga que tiene disponibilidad cargada | Error 50014 | ✅ OK |
| 21 | Cambiar el rol de una odontóloga recién cargada, sin actividad | Permitido | ✅ OK |
| 22 | `usp_CrearTurno` sin duración: el turno dura 30 minutos | Permitido | ✅ OK |
| 23 | `usp_CrearTurno` con duración de 45 minutos | Permitido | ✅ OK |
| 24 | `usp_CrearTurno` respeta las reglas: turno superpuesto | Error 50004 | ✅ OK |
| 25 | `usp_CrearTurno` con duración cero | Error 50015 | ✅ OK |
| 26 | Sobreturno marcado en un horario ya ocupado | Permitido | ✅ OK |
| 27 | Turno común en el horario de un sobreturno (el horario principal estaba libre) | Permitido | ✅ OK |
| 28 | Sobreturno fuera de la disponibilidad | Error 50005 | ✅ OK |
| 29 | Pasar a turno común un sobreturno que se superpone con otro turno | Error 50004 | ✅ OK |
| 30 | Dar un turno a un paciente con deuda vencida (4 días) | Error 50019 | ✅ OK |
| 31 | Dar un turno a un paciente con deuda todavía no vencida (2 días) | Permitido | ✅ OK |
| 32 | Reactivar el turno cancelado de un paciente con deuda vencida | Error 50019 | ✅ OK |
| 33 | Reprogramar un turno que ya tenía un paciente con deuda vencida | Permitido | ✅ OK |

Pruebas 26 a 33: migración 08, a partir de las respuestas del consultorio. Los **sobreturnos** se permiten solo si se marcan (`EsSobreturno = 1`); dos turnos comunes que se pisan siguen dando error. Con **deuda vencida** (más de 3 días, el mismo plazo que `vw_AlertaDeuda`) no se dan turnos nuevos, pero sí se puede reprogramar uno que ya existía.

Las pruebas 13, 16, 18 y 22 eran huecos antes de la migración 04. La duración por defecto se resuelve con el procedimiento `usp_CrearTurno`: un `INSERT` directo en `Turno` sigue exigiendo `FechaHoraFin`, porque es obligatoria y SQL Server rechaza la fila antes de que corra cualquier trigger.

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

## Saldos y alertas de deuda ([04_prueba_deudas.sql](../base-de-datos/pruebas/04_prueba_deudas.sql))

Vistas `vw_SaldoCargo`, `vw_DeudaPaciente` y `vw_AlertaDeuda` (migración 05). Cada prueba crea su propio paciente y calcula las fechas desde hoy, así el resultado no depende del día en que se corra.

| # | Prueba | Esperado | Resultado |
|---|---|---|---|
| 1 | Cargo sin pagos: el saldo es el importe completo | Permitido | ✅ OK |
| 2 | Pago parcial: el saldo baja a lo que falta pagar | Permitido | ✅ OK |
| 3 | Cargo pagado por completo: el paciente no figura como deudor | Permitido | ✅ OK |
| 4 | Un cargo anulado no genera deuda | Permitido | ✅ OK |
| 5 | Deuda de hace 3 días: todavía no hay alerta | Permitido | ✅ OK |
| 6 | Deuda de hace 4 días: aparece la alerta | Permitido | ✅ OK |
| 7 | Dos cargos (uno viejo y uno de hoy): total y parte vencida por separado | Permitido | ✅ OK |
| 8 | Pago sin aplicar: se muestra como saldo a favor, no baja la deuda | Permitido | ✅ OK |
| 9 | La alerta muestra la fecha del último contacto por la deuda | Permitido | ✅ OK |

## Consultas, registros del mismo paciente y cuestionarios ([05_prueba_consultas.sql](../base-de-datos/pruebas/05_prueba_consultas.sql))

Migración 06. Que una foto, un cargo, un comprobante o una consulta apunten a registros **del mismo paciente** se controla con claves foráneas compuestas (`(IdConsulta, IdPaciente)` → `Consulta`), sin triggers: por eso el error es el 547.

| # | Prueba | Esperado | Resultado |
|---|---|---|---|
| 1 | Registrar una consulta a cargo de la odontóloga | Permitido | ✅ OK |
| 2 | Registrar una consulta a cargo de una recepcionista | Error 50016 | ✅ OK |
| 3 | Vincular la consulta al turno del mismo paciente | Permitido | ✅ OK |
| 4 | Vincular la consulta al turno de otro paciente | Error 547 (FK) | ✅ OK |
| 5 | Dos consultas para el mismo turno | Error 2601 (índice único) | ✅ OK |
| 6 | Varias consultas sin turno (urgencias) para el mismo paciente | Permitido | ✅ OK |
| 7 | Registrar una consulta sobre un turno cancelado | Error 50017 | ✅ OK |
| 8 | Cambiar el rol de una odontóloga que tiene consultas | Error 50014 | ✅ OK |
| 9 | Foto del paciente asociada a su consulta (y otra sin consulta) | Permitido | ✅ OK |
| 10 | Foto asociada a la consulta de otro paciente | Error 547 (FK) | ✅ OK |
| 11 | Cargo asociado a la consulta de otro paciente | Error 547 (FK) | ✅ OK |
| 12 | Comprobante asociado al pago de otro paciente | Error 547 (FK) | ✅ OK |
| 13 | Cambiar el paciente de una consulta que ya tiene fotos | Error 547 (FK) | ✅ OK |
| 14 | Completar el cuestionario dos veces: quedan las dos versiones | Permitido | ✅ OK |
| 15 | Modificar las respuestas de un cuestionario ya cargado | Error 50018 | ✅ OK |
| 16 | Borrar un cuestionario | Error 50018 | ✅ OK |
| 17 | Cargar la firma de un cuestionario que todavía no la tenía | Permitido | ✅ OK |
| 18 | Reemplazar una firma ya cargada | Error 50018 | ✅ OK |

## Permisos de la aplicación ([06_prueba_permisos.sql](../base-de-datos/pruebas/06_prueba_permisos.sql))

Migración 07. Cada prueba actúa como un usuario de `rol_aplicacion` (`EXECUTE AS USER`). Detalle del rol en [operacion.md](operacion.md).

| # | Prueba | Esperado | Resultado |
|---|---|---|---|
| 1 | Leer pacientes y la vista de deudas | Permitido | ✅ OK |
| 2 | Registrar un paciente y corregir sus datos | Permitido | ✅ OK |
| 3 | Dar un turno con `usp_CrearTurno` y cancelarlo (el historial lo escriben los triggers) | Permitido | ✅ OK |
| 4 | Borrar una disponibilidad cargada | Permitido | ✅ OK |
| 5 | Cobrar, aplicar el pago y desaplicarlo | Permitido | ✅ OK |
| 6 | Registrar una acción en la auditoría | Permitido | ✅ OK |
| 7 | Borrar un paciente | Error 229 (permiso) | ✅ OK |
| 8 | Borrar un cargo (se anula, no se borra) | Error 229 (permiso) | ✅ OK |
| 9 | Escribir a mano en el historial de turnos | Error 229 (permiso) | ✅ OK |
| 10 | Modificar un registro de la auditoría | Error 229 (permiso) | ✅ OK |
| 11 | Desactivar los triggers de `Turno` | Error 1088 | ✅ OK |
| 12 | Vaciar una tabla (`TRUNCATE`) | Error 1088 | ✅ OK |
| 13 | Borrar una tabla | Error 3701 | ✅ OK |
| 14 | Crear una tabla | Error 262 | ✅ OK |

## Auditoría de cobros, ficha, estudios, facturas y cuestionario ([07_prueba_auditoria_y_ficha.sql](../base-de-datos/pruebas/07_prueba_auditoria_y_ficha.sql))

Migración 09. Desde esta migración, registrar o cambiar un cargo o un pago exige identificar al usuario (`sp_set_session_context`), igual que los turnos: la auditoría guarda quién lo hizo.

| # | Prueba | Esperado | Resultado |
|---|---|---|---|
| 1 | Registrar un cargo deja el alta en la auditoría, con usuario e importe | Permitido | ✅ OK |
| 2 | Anular un cargo queda como "Anulacion", con el estado anterior y el nuevo | Permitido | ✅ OK |
| 3 | Corregir el importe de un pago guarda el importe anterior | Permitido | ✅ OK |
| 4 | Aplicar y desaplicar un pago deja el alta y la baja de la aplicación | Permitido | ✅ OK |
| 5 | Registrar un cobro sin identificar al usuario | Error 50007 | ✅ OK |
| 6 | Cargar la factura de una transferencia la saca de "sin factura" | Permitido | ✅ OK |
| 7 | Dos pagos con el mismo número de factura | Error 2601 (índice único) | ✅ OK |
| 8 | Cargar el PDF de una factura sin su número | Error 547 (CHECK) | ✅ OK |
| 9 | Registrar una alergia como alerta y después darla de baja | Permitido | ✅ OK |
| 10 | Dar de baja un antecedente sin decir quién | Error 547 (CHECK) | ✅ OK |
| 11 | Antecedente de un tipo que no existe | Error 547 (CHECK) | ✅ OK |
| 12 | Cargar una panorámica con su fecha; sin tipo queda como "Otro" | Permitido | ✅ OK |
| 13 | Estudio de un tipo que no existe | Error 547 (CHECK) | ✅ OK |
| 14 | La versión 1 del cuestionario está vigente con sus 9 preguntas y la declaración | Permitido | ✅ OK |
| 15 | Completar el cuestionario con respuestas que no son JSON | Error 547 (CHECK) | ✅ OK |
| 16 | Completar la versión 1 del cuestionario con su formato de respuestas | Permitido | ✅ OK |

## Odontograma ([08_prueba_odontograma.sql](../base-de-datos/pruebas/08_prueba_odontograma.sql))

Migración 10. Numeración internacional (FDI), 5 caras por pieza, rojo = a realizar y azul = realizado, un único odontograma por paciente que se actualiza, y la limpieza para toda la boca (decisiones de la odontóloga).

| # | Prueba | Esperado | Resultado |
|---|---|---|---|
| 1 | El catálogo tiene 52 piezas: 32 permanentes y 20 temporales | Permitido | ✅ OK |
| 2 | Caries en la cara oclusal de la 16: a realizar (rojo) y después realizada (azul) | Permitido | ✅ OK |
| 3 | Marcar como realizado sin decir cuándo ni quién | Error 547 (CHECK) | ✅ OK |
| 4 | Marcar una pieza que no existe (19) | Error 547 (FK) | ✅ OK |
| 5 | Extracción marcada en una sola cara | Error 547 (CHECK) | ✅ OK |
| 6 | Limpieza para toda la boca (sin pieza) | Permitido | ✅ OK |
| 7 | Limpieza en una pieza | Error 547 (CHECK) | ✅ OK |
| 8 | Caries sin indicar la pieza | Error 547 (CHECK) | ✅ OK |
| 9 | Referencia "Otro" sin decir qué es | Error 547 (CHECK) | ✅ OK |
| 10 | Dos caries pendientes iguales en la misma cara | Error 2601 (índice único) | ✅ OK |
| 11 | Una caries nueva en una cara que ya tuvo una caries realizada | Permitido | ✅ OK |
| 12 | Dar de baja una marca cargada por error: sale del odontograma pero queda guardada | Permitido | ✅ OK |
| 13 | Marca asociada a la consulta de otro paciente | Error 547 (FK) | ✅ OK |
| 14 | Datos generales: un único odontograma por paciente | Error 2627 (clave primaria) | ✅ OK |
| 15 | La odontóloga carga una telerradiografía que le mandaron por mail | Permitido | ✅ OK |
| 16 | Estudio con un origen que no existe | Error 547 (CHECK) | ✅ OK |

## Obras sociales, planes y aranceles ([11_prueba_obras_sociales.sql](../base-de-datos/pruebas/11_prueba_obras_sociales.sql))

Migración 15. La base garantiza que el plan del paciente y cada valor de una lista sean de la misma obra social (claves foráneas compuestas, como en la migración 06).

| # | Prueba | Esperado | Resultado |
|---|---|---|---|
| 1 | Paciente con obra social y un plan de ella | Permitido | ✅ OK |
| 2 | Paciente con obra social y sin plan | Permitido | ✅ OK |
| 3 | Paciente con un plan de otra obra social | Error 547 (FK) | ✅ OK |
| 4 | Paciente con plan y sin obra social | Error 547 (CHECK) | ✅ OK |
| 5 | Obra social con nombre repetido | Error 2627 (UNIQUE) | ✅ OK |
| 6 | Plan con edad mínima mayor que la máxima | Error 547 (CHECK) | ✅ OK |
| 7 | Mismo código de práctica dos veces en una obra social | Error 2627 (UNIQUE) | ✅ OK |
| 8 | Lista sin indicar quién la carga: queda la usuaria de la sesión | Permitido | ✅ OK |
| 9 | Dos listas de una obra social con la misma vigencia | Error 2627 (UNIQUE) | ✅ OK |
| 10 | Arancel de una práctica y un plan de la obra social de la lista | Permitido | ✅ OK |
| 11 | Arancel con una práctica de otra obra social | Error 547 (FK) | ✅ OK |
| 12 | Arancel con un plan de otra obra social | Error 547 (FK) | ✅ OK |
| 13 | Arancel declarado de otra obra social que su lista | Error 547 (FK) | ✅ OK |
| 14 | Arancel con importe negativo | Error 547 (CHECK) | ✅ OK |
| 15 | La aplicación borra una lista cargada por error y se van sus valores | Permitido | ✅ OK |
| 16 | La aplicación borra una obra social | Error 229 (permiso) | ✅ OK |
| 17 | La aplicación borra una práctica | Error 229 (permiso) | ✅ OK |
| 18 | La aplicación desactiva un plan | Permitido | ✅ OK |

## Conclusión

- Los 13 triggers y el procedimiento `usp_CrearTurno` **funcionan** tal como están escritos.
- ~~Disponibilidad: bloquear o avisar~~ → resuelto en la migración 02 (avisar y marcar).
- ~~Pagos: faltan controles en `Cargo` y `Pago`~~ → resuelto en la migración 03.
- ~~Roles y coherencia del turno~~ → resuelto en la migración 04.
- ~~Saldos y alertas de deuda~~ → construido en la migración 05 (vistas).
- ~~Odontóloga y turno en `Consulta`, registros cruzados entre pacientes, versiones de cuestionarios~~ → resuelto en la migración 06.
- ~~Obras sociales~~ → planes y listas de valores en la migración 15. Falta el tratamiento de cada paciente con sus cuotas y la liquidación mensual a cada obra social.
