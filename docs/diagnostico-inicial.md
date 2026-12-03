# Diagnóstico inicial de la base de datos

Fecha: 2 de diciembre de 2026
Alcance: auditoría de solo lectura de la base `SistemaOdontologico` (SQL Server Express). No se modificó nada.

El esquema completo exportado de la base real está en [`base-de-datos/01_esquema_actual.sql`](../base-de-datos/01_esquema_actual.sql).

## 1. Qué existe

| Elemento | Cantidad | Detalle |
|---|---|---|
| Tablas | 19 | Ver lista abajo |
| Claves foráneas | 34 | Todas con `NO ACTION` (no hay borrado en cascada) |
| Restricciones CHECK | 20 | Estados, importes y horarios |
| Triggers | 5 | Turnos, disponibilidad y aplicación de pagos |
| Procedimientos almacenados | 0 | |
| Vistas / funciones | 0 | |
| Backend / frontend | No existen | |

Datos actuales: solo registros de prueba (1 usuario odontóloga, 1 paciente, 1 consulta, 1 cargo de $30.000 y 1 pago parcial de $10.000 aplicado a ese cargo). `Turno`, `Disponibilidad`, `CuestionarioMedico`, `Foto`, `FirmaConsulta` y `Auditoria` están vacías.

### Tablas reales vs. modelo conceptual

| Modelo conceptual | Tabla real |
|---|---|
| Paciente | `Paciente` (incluye obra social, n.º de afiliado y plan como texto) |
| HistoriaClinica | **No existe como tabla.** La información general queda repartida entre `Paciente` y `CuestionarioMedico` |
| Cuestionario | `CuestionarioMedico` (cada vez que el paciente lo completa se agrega una fila; respuestas en `Respuestas nvarchar(max)`) |
| VersionCuestionario | `VersionFormularioMedico` (versiones del **formulario en blanco**, no de las respuestas) |
| Consulta | `Consulta` |
| Procedimiento | `Procedimiento` |
| Firma | `FirmaConsulta` (una por consulta, restricción UNIQUE) |
| Foto | `Foto` (por paciente y, opcionalmente, por consulta) |
| Turno | `Turno` (incluye llegada y confirmación de la atención) |
| HistorialTurno | `HistorialTurno` |
| Disponibilidad | `Disponibilidad` (estados `Disponible` / `Bloqueada`) |
| Tarifa | `Tarifa` (con vigencia desde/hasta) |
| Cargo | `Cargo` (estados `Activo` / `Anulado`) |
| Pago | `Pago` (métodos `Efectivo` / `Transferencia`) |
| PagoCargo | `PagoCargo` |
| Comprobante | `ComprobantePago` (comprobantes de transferencia con estado de revisión) |
| Usuario | `Usuario` (roles `Odontologa` / `Recepcionista`) |
| Auditoria | `Auditoria` |
| — | `Notificacion` (no figuraba en el modelo) |
| — | `ContactoDeuda` (registro de contactos por deuda; no figuraba) |

Fotos, firmas y comprobantes se guardan como rutas (`RutaRelativa`, `RutaFirma`), con los archivos fuera de SQL Server, tal como se había decidido.

### Triggers

| Trigger | Tabla | Qué hace | Error |
|---|---|---|---|
| `TR_Turno_EvitarSuperposicion` | Turno | Impide dos turnos `Reservado` superpuestos para la misma odontóloga | 50004 |
| `TR_Turno_ValidarDisponibilidad` | Turno | Exige que un turno reservado caiga dentro de una disponibilidad y fuera de bloqueos | 50005 |
| `TR_Turno_RegistrarHistorial` | Turno | Graba cada alta o cambio en `HistorialTurno`; exige usuario vía `SESSION_CONTEXT` y motivo al cancelar | 50007, 50008 |
| `TR_Disponibilidad_ProtegerTurnos` | Disponibilidad | **Bloquea** cualquier cambio de disponibilidad que deje turnos reservados afuera | 50006 |
| `TR_PagoCargo_ValidarAplicacion` | PagoCargo | Pago y cargo del mismo paciente, sin cargos anulados, sin aplicar más que el pago ni más que el cargo | 50001, 50009, 50002, 50003 |

Nota: `TR_Turno_RegistrarHistorial` rechaza cualquier alta o modificación de turnos si antes no se ejecutó `EXEC sp_set_session_context 'IdUsuario', <id>;`. Es intencional, pero hay que tenerlo en cuenta al probar desde SSMS.

## 2. Reglas de negocio

| Regla | Estado | Comentario |
|---|---|---|
| Sin turnos superpuestos | ✅ | Trigger; ignora cancelados. Desde la migración 08 se permiten sobreturnos si se marcan (`EsSobreturno`) |
| Sin turnos nuevos con deuda vencida | ✅ | Pedido del consultorio. Migración 08: error 50019 con deuda de más de 3 días |
| Turno y consulta son entidades distintas | ✅ | Tablas separadas |
| Llegada separada de la confirmación de la atención | ✅ | Columnas distintas en `Turno` + CHECK coherentes |
| Estados de asistencia Ausente / Tardanza / Presente | ✅ | Más `Pendiente` como estado inicial |
| Historial de cambios de turnos | ✅ | Trigger con usuario y motivo de cancelación |
| Pagos parciales; cargos y pagos separados | ✅ | `PagoCargo` bien validado; desde la migración 03 también se controlan los cambios en `Cargo` y `Pago` |
| Firma vinculada a la consulta | ✅ | UNIQUE por consulta |
| Cuestionarios versionados sin sobrescribir | 🟡 → ✅ | Se agregaba una fila por cada vez, pero nada impedía hacer UPDATE o DELETE de las anteriores. Resuelto en la migración 06: solo se puede cargar la firma si todavía no estaba |
| Turno de 30 min por defecto | 🟡 → ✅ | Resuelto en la migración 04 con el procedimiento `usp_CrearTurno` |
| Permisos por rol | 🟡 → ✅ | Resuelto en la base (migración 04): turnos y disponibilidad solo para odontólogas. La confirmación de la atención quedó abierta a las dos usuarias en la migración 08, porque el consultorio respondió que "ambas pueden hacer todo". Los permisos de pantalla se resuelven en la aplicación |
| Confirmar solo si el paciente llegó | ✅ | Agregado en la migración 04: no se confirma la atención de un paciente Ausente o sin llegada registrada |
| Cambio de disponibilidad → notificar, no reprogramar | ❌ → ✅ | El trigger **bloqueaba** el cambio. Resuelto en la migración 02: marca el turno y avisa a recepción |
| Consulta con odontóloga responsable y turno | ❌ → ✅ | `Consulta` no tenía `IdOdontologa` ni `IdTurno`. Agregados en la migración 06 (odontóloga obligatoria, turno opcional y como mucho una consulta por turno) |
| Alerta de deudas con más de 3 días | ❌ → ✅ | Construido en la migración 05: vistas `vw_SaldoCargo`, `vw_DeudaPaciente` y `vw_AlertaDeuda` |
| Tarifas y condiciones por obra social (token OSDE, copago Swiss Medical) | ❌ | `ObraSocial` es texto libre; `Tarifa` no se vincula a coberturas |
| Auditoría de acciones | ❌ → ✅ | La tabla existía pero nada la llenaba. El consultorio la pidió para cobros y turnos: los turnos ya tenían `HistorialTurno`, y la migración 09 audita cargos, pagos y aplicaciones de pago |
| Historia clínica general del paciente | ❌ → ✅ | No existía. Migración 09: `AntecedentePaciente` (alergias, enfermedades, medicación, observaciones; las importantes se marcan como alerta) |

## 3. Inconsistencias a decidir antes de modificar

1. ~~**Disponibilidad.** La regla dice "detectar y notificar"; el trigger bloquea.~~ Resuelto (migración 02): se decidió avisar y marcar con `Turno.TieneConflictoHorario`.
2. ~~**`Notificacion.IdConsulta` es obligatorio.**~~ Resuelto en parte (migración 02): ahora una notificación puede apuntar a un turno y dirigirse a un rol. Para las alertas de deuda todavía falta poder referirse a un paciente o a un cargo.
3. ~~**Integridad de pagos fuera de `PagoCargo`.**~~ Resuelto (migración 03): triggers en `Cargo` y `Pago`; para anular un cargo pagado hay que desaplicar sus pagos primero. (Antes: anular un cargo con pagos aplicados, o bajar el importe de un `Pago` o `Cargo` ya aplicado, no se controlaba.)
4. ~~**Referencias cruzadas sin validar.**~~ Resuelto (migración 06) con claves foráneas compuestas: `Foto.IdConsulta`, `Cargo.IdConsulta`, `ComprobantePago.IdPago` y el nuevo `Consulta.IdTurno` solo pueden apuntar a registros del mismo paciente.
5. ~~**Métodos de pago.**~~ Confirmado por el consultorio: solo efectivo y transferencia, como está.
6. ~~**Alertas programadas.**~~ Resuelto (migración 05): como SQL Server Express no ejecuta trabajos del Agent, la alerta de deudas es una vista (`vw_AlertaDeuda`) que la aplicación consulta.

## 4. Verificación de los triggers

Los 5 triggers se probaron el 2/12/2026: funcionan tal como están escritos. El detalle y los huecos que quedaron confirmados están en [resultados-pruebas.md](resultados-pruebas.md).
