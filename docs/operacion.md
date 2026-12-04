# Operación de la base

Cómo se cuida la base una vez que tiene datos reales: backups, acceso de la aplicación y mantenimiento del esquema.
Scripts: [`base-de-datos/mantenimiento/`](../base-de-datos/mantenimiento/)

## Backups

SQL Server Express no trae el Agent (el programador de trabajos de SQL Server), así que el backup lo dispara el **Programador de tareas de Windows**.

| Script | Qué hace |
|---|---|
| `programar_backup.ps1` | Se corre **una vez**. Crea `C:\BackupsOdonto`, le da permiso de escritura al servicio de SQL Server y programa la tarea *Backup SistemaOdontologico* todos los días a las 20:00 (si la PC estaba apagada, corre apenas se prende) |
| `backup.ps1` | Lo corre la tarea. Backup completo con `CHECKSUM`, lo verifica con `RESTORE VERIFYONLY`, borra los de más de 14 días y anota todo en `backup.log` |
| `probar_restauracion.ps1` | Restaura el último backup como una base aparte, compara la cantidad de filas de cada tabla con la real y la borra. Correrlo una vez por mes |

```powershell
powershell -ExecutionPolicy Bypass -File base-de-datos\mantenimiento\programar_backup.ps1
powershell -ExecutionPolicy Bypass -File base-de-datos\mantenimiento\probar_restauracion.ps1
```

Probado el 2/12/2026: la tarea generó el backup (7,6 MB), se verificó, y la restauración devolvió las 19 tablas con las mismas filas que la base real.

**Decisiones y límites:**

- **Por qué hace falta darle permiso a la carpeta:** el archivo `.bak` no lo escribe tu usuario sino el servicio de SQL Server (`NT Service\MSSQL$SQLEXPRESS`).
- **Cuánto se puede perder:** la base está en modelo de recuperación `SIMPLE`, así que se recupera hasta el último backup. Con un backup diario, en el peor caso se pierde un día de carga. Para un consultorio chico es razonable. Si no alcanzara, se pasa a modelo `FULL` con backups del log cada hora.
- **Pendiente: copia fuera de la PC.** Los backups quedan en el mismo disco que la base. Si se rompe el disco o se pierde la PC, se pierde todo. Hay que definir con el consultorio adónde se copian (disco externo, nube).

## Acceso de la aplicación: `rol_aplicacion`

Migración [07](../base-de-datos/07_migracion_rol_aplicacion.sql). La aplicación no se conecta como administrador sino con un usuario en `rol_aplicacion`. Así, si tuviera un error (por ejemplo, una inyección SQL), el daño queda limitado a lo que el rol permite.

| Puede | No puede |
|---|---|
| Leer, insertar y modificar en tablas y vistas | Borrar pacientes, cargos, pagos, consultas, etc. (se anulan o cancelan) |
| Ejecutar procedimientos (`usp_CrearTurno`) | Escribir a mano el historial de turnos |
| Borrar disponibilidad y aplicaciones de pago (`PagoCargo`) | Modificar la auditoría (solo agregar) |
| | Crear, cambiar o borrar tablas, triggers o procedimientos; desactivar triggers; `TRUNCATE` |

Los triggers sí escriben en `HistorialTurno` aunque el rol no pueda: el trigger y la tabla tienen el mismo dueño (`dbo`) y SQL Server no vuelve a revisar permisos dentro de esa cadena (*ownership chaining*).

La instancia usa **solo autenticación de Windows**, así que no hay contraseñas guardadas: la aplicación entra con la cuenta de Windows con la que corre. Cuando exista esa cuenta:

```powershell
sqlcmd -S ".\SQLEXPRESS" -E -C -i base-de-datos\mantenimiento\crear_usuario_aplicacion.sql -v Cuenta="PC-CONSULTORIO\Recepcion"
```

Las 14 pruebas de permisos están en [resultados-pruebas.md](resultados-pruebas.md).

## Migrador

`src/SistemaOdonto.Migrador` (DbUp) aplica los scripts de `base-de-datos/`, que se embeben al compilar. Registra lo aplicado en `control.MigracionAplicada`; el esquema `control` queda fuera del alcance de `rol_aplicacion` y del export.

```powershell
dotnet run --project src/SistemaOdonto.Migrador -- --cadena "Server=.\SQLEXPRESS;Database=SistemaOdontologico;Integrated Security=true;TrustServerCertificate=true"
```

- **Base vacía** (con `--crear-base` la crea, con intercalación `Modern_Spanish_CI_AS`): ejecuta `01_esquema_actual.sql` y registra todas las migraciones como aplicadas, porque ese script ya las incluye.
- **Base con historial**: ejecuta solo las migraciones nuevas, en orden.
- **Base con tablas pero sin historial**: se niega, salvo con `--marcar-existentes`, que registra las migraciones como aplicadas sin ejecutarlas. Así se dio de alta la base local (con las migraciones 02 a 10 ya aplicadas a mano).

Quita las líneas `CREATE DATABASE`/`USE SistemaOdontologico` de los scripts, para poder usar otro nombre de base y porque Azure SQL no admite `USE`.

## Usuarias e inicio de sesión

El ingreso pide email y contraseña (mínimo 12 caracteres). Al principio también pedía un código de una app del teléfono, pero el cliente decidió no usarlo (2026-12-03, migración [14](../base-de-datos/14_migracion_sin_codigo_app.sql)). Como el sistema se va a usar desde fuera del consultorio, la contraseña es la única barrera: conviene que sea larga, propia de cada usuaria y que no se anote a la vista.

Mientras no haya pantalla de administración, las usuarias se crean desde la consola (la contraseña se pide sin mostrarla):

```powershell
dotnet run --project src/SistemaOdonto.Api -- usuario --email ana@consultorio.com --nombre "Ana" --rol Odontologa
dotnet run --project src/SistemaOdonto.Api -- usuario --email ana@consultorio.com                      # cambiar contraseña
dotnet run --project src/SistemaOdonto.Api -- usuario --email ana@consultorio.com --desbloquear       # no esperar los 15 minutos
```

Reglas:

- 5 contraseñas mal puestas seguidas bloquean la cuenta 15 minutos. Un ingreso correcto vuelve el contador a cero. Cambiar la contraseña desde la consola también desbloquea.
- Además, cada IP puede hacer como máximo 20 pedidos de ingreso por minuto.
- La sesión dura 8 horas y se renueva con el uso. Cambiar la contraseña o desactivar a la usuaria cierra sus sesiones abiertas. Si la sesión vence mientras se trabaja, la pantalla vuelve al ingreso con un aviso y, al ingresar, sigue en la misma página.
- La sesión viaja en una cookie `HttpOnly` y `SameSite=Strict`: el JavaScript de la página no puede leerla y otros sitios no pueden usarla.
- Las contraseñas se guardan con PBKDF2 (ASP.NET Core Identity).

**Claves de Data Protection:** cifran las cookies de sesión. Localmente quedan en el perfil de Windows. En Azure hay que guardarlas en un lugar persistente (`DataProtection:DirectorioClaves`, o Blob Storage + Key Vault): si se pierden, se cierran todas las sesiones y hay que volver a ingresar.

## Pacientes

Ambas usuarias pueden ver, cargar y editar pacientes.

- **Búsqueda:** por apellido, nombre o DNI, sin importar mayúsculas ni acentos ("lopez" encuentra a "López"). Si se escriben varias palabras, tienen que aparecer todas.
- **DNI:** se guarda sin puntos ni espacios ("30.123.456" queda como "30123456"), así que no se puede cargar dos veces el mismo paciente escribiéndolo distinto.
- **Obra social y plan:** se eligen de las listas de la sección "Obras sociales" (o particular). Una obra social o un plan dados de baja no se ofrecen para pacientes nuevos, pero quien ya los tenía los conserva. Si el plan tiene límite de edad (Medifé: ortodoncia de 8 a 18 años) y el paciente no entra, el formulario avisa pero deja guardar: la decisión es del consultorio.
- **Antecedentes:** alergias, enfermedades, medicación y observaciones. Los marcados como alerta se muestran destacados en rojo al abrir la ficha. No se editan ni se borran: se dan de baja, y queda registrado quién y cuándo.
- **Deuda:** la ficha y la lista muestran lo que debe el paciente; si está vencida (más de 3 días), avisa que no se le pueden dar turnos nuevos.
- Los pacientes no se borran (tienen historia clínica, turnos y cobros).

## Obras sociales y aranceles

Ambas usuarias pueden cargarlas (migración [15](../base-de-datos/15_migracion_obras_sociales.sql)).

- **Planes:** cada obra social tiene sus planes, con la edad que cubre la ortodoncia si tiene límite. No se borran: se dan de baja.
- **Prácticas:** el catálogo de cada obra social, con su código ("06.03.01"). Se crean solas al importar una planilla.
- **Listas de valores:** cada lista rige desde una fecha hasta que empieza la siguiente; la vigente se marca en verde. Las viejas se guardan, porque cada mes se liquida con los valores de ese mes. Una lista cargada por error se puede borrar (con sus valores).
- **Importar planilla:** sirve para la de Galeno o cualquier .xlsx con una fila de títulos "Cod. | Detalle | planes…". Un título con "/" vale para varios planes ("AZUL / BLANCO"). Los planes tienen que estar cargados con el mismo nombre (sin importar mayúsculas ni tildes); si falta alguno, avisa cuál y no carga nada. Lo que está a la derecha de la tabla (las cuentas de copago) y las filas de normas se ignoran.
- **Lista a mano:** para Medifé y las que mandan foto o PDF. Conviene crearla copiando la anterior y corregir solo lo que cambió: cada casilla se guarda al pasar a la siguiente, y vaciarla significa que ese plan no cubre la práctica.
- Los importes se escriben como en el consultorio: `12.345,67`.
- Los valores reales no se guardan en el repositorio (es público): las planillas están excluidas en `.gitignore` y la base de demo arranca sin listas.

## Agenda

Ambas usuarias dan, mueven y cancelan turnos y registran la llegada.

- **Horarios de atención** (Agenda → Horarios de atención): un turno solo se puede dar si entra completo en un horario "Atiende". Para los martes y jueves de 6 a 14 se carga cada día una vez con "Repetir 6 meses". Un bloqueo ("No atiende") pisa lo que haya: vacaciones, un trámite. Dos horarios "Atiende" superpuestos se rechazan.
- **Quitar un horario o cargar un bloqueo** sobre turnos ya dados no los borra: la base los marca "Fuera de horario", la agenda lo avisa arriba y queda una notificación para recepción. Se resuelve reprogramando o cancelando.
- **Turnos:** 30 minutos por defecto; el cementado de brackets, 1 hora. Dos turnos no se pisan, salvo que uno se marque como **sobreturno**. A un paciente con deuda vencida no se le dan turnos. No se dan turnos en días pasados (el mismo día sí, para anotar a quien llegó sin turno).
- **Horarios libres:** la semana muestra los huecos de 30 minutos que quedan; al tocar uno se abre el turno con fecha y hora cargadas.
- **Cancelar** pide el motivo. Los cancelados se ven con "Ver cancelados".
- **Asistencia:** el día del turno, "Llegó" o "Llegó tarde" guardan la hora y quién la registró; "Faltó" aparece una vez pasada la hora. Con la llegada registrada se confirma la atención. Mientras no esté confirmada, "Deshacer" corrige un error. Después de registrar la asistencia el turno ya no se mueve ni se cancela.
- **Historial:** cada alta, cambio de horario, cancelación o cambio de asistencia queda en `HistorialTurno` con la usuaria que lo hizo. La API le dice a SQL Server quién es en cada conexión (`SESSION_CONTEXT('IdUsuario')`, de solo lectura); sin eso, la base rechaza el cambio.
- Las reglas que cruzan turnos (superposición, horario, deuda) las controla la base al guardar, así dos personas no pueden dar el mismo horario a la vez.

## Cobros y deudas

Ambas usuarias cobran. Todo se hace desde la **cuenta** en la ficha del paciente; la sección "Cobros y deudas" lista deudores y transferencias sin factura.

- **Cargos** (lo que el paciente debe): concepto, importe y fecha. Sin fecha queda la de hoy; una fecha anterior sirve para pasar deudas de las fichas en papel. Nunca futura.
- **Importes:** se escriben como en Argentina, con punto para los miles y coma para los centavos ("25.000", "1.500,50"). "1500.5" (punto con 1 o 2 cifras) también se toma como decimal.
- **Pagos:** importe, efectivo o transferencia. Al cobrar, lo recibido se **reparte solo entre las deudas más viejas**, y recepción lo puede cambiar a mano antes de guardar (decisión del cliente del 3/12/2026; antes se elegía siempre a mano y, si se olvidaba, el pago quedaba a favor con la deuda a la vista). Lo que no se aplica queda **a favor** y se aplica después con "Aplicar a cargos". "Quitar" deshace una aplicación.
- **Deuda vencida:** saldo de cargos con más de 3 días. Con deuda vencida no se dan turnos nuevos.
- **Anular** un cargo o un pago pide el motivo y no se deshace. No se borra nada: queda tachado con su motivo, y todo pasa por `Auditoria`. Anular un cargo pagado deja esa plata a favor; anular un pago aplicado hace que esos cargos vuelvan a deberse (migración 12).
- **Factura:** las transferencias sin número de factura aparecen en "Cobros y deudas" hasta que se carga.
- **Contactos por la deuda:** llamados, mails o charlas con el resultado ("Paga el jueves"); el último se ve en la lista de deudores.
- Los importes los vuelve a controlar la base (un pago no se aplica por más de lo que vale ni un cargo recibe más de lo que debe), así dos cobros simultáneos no dejan saldos negativos.

## Consultas (historia clínica)

La odontóloga anota la consulta desde el turno: cuando el paciente llegó, la tarjeta del turno muestra **"Anotar consulta"** y abre la ficha con el formulario. Guardarla marca el turno como atendido. También se puede anotar una consulta sin turno desde "Nueva consulta" en la ficha.

- **Qué se anota:** motivo, trabajos realizados (uno por renglón), evolución y próximo control (fecha y nota). Hace falta al menos un trabajo o la evolución. Un turno tiene una sola consulta.
- **Correcciones:** la consulta se puede corregir **hasta el final del día en que se anotó**. Después queda fija y solo se le agregan **aclaraciones** con fecha y autora (decisión del cliente). La base lo controla con triggers (errores 50023 y 50024, migración 13), así que tampoco se puede cambiar por fuera de la aplicación; las aclaraciones no se modifican.
- **Cobro:** recepción genera el cargo **desde la consulta** (concepto sugerido: los trabajos; el importe lo pone ella) o marca que **no se cobra**, con motivo. Las consultas pendientes aparecen en "Cobros y deudas" → "Consultas sin cobrar". El cargo queda unido a la consulta y lleva su fecha.

## Pendiente antes de publicar en Azure

- **Hora:** Azure SQL Database trabaja siempre en UTC. Las vistas y valores por defecto de la base que usan `SYSDATETIME()`/`GETDATE()` (por ejemplo, los días de deuda, qué turnos son "futuros" al quitar un horario, o hasta cuándo se puede corregir una consulta del día) darían 3 horas de diferencia. La aplicación ya manda la hora argentina en lo nuevo; falta revisar la base.
- **Claves de Data Protection** en un lugar persistente (ver arriba).
- **Rutas del frontend:** al recargar `/pacientes/7`, el servidor tiene que devolver `index.html` (`MapFallbackToFile`).
- **IP real detrás del proxy** de App Service (`ForwardedHeaders`) para que el límite de intentos por IP funcione.

## Pruebas de la API

Las pruebas de integración (`tests/SistemaOdonto.Pruebas.Integracion`) levantan la API completa contra una base creada con el migrador para esa corrida, y la borran al final. Necesitan un SQL Server:

```powershell
$env:SISTEMAODONTO_PRUEBAS_SQL = 'Server=.\SQLEXPRESS;Integrated Security=true;TrustServerCertificate=true'
dotnet test
```

Sin la variable, esas pruebas se omiten. En CI usan el contenedor de SQL Server.

## Pruebas SQL

```powershell
.\base-de-datos\pruebas\ejecutar_pruebas.ps1                                   # base real
.\base-de-datos\pruebas\ejecutar_pruebas.ps1 -Base OtraBase -DatosMinimos      # base recién creada
```

Reemplaza el `USE` de cada suite por la base indicada y sale con error si alguna prueba falla. `-DatosMinimos` carga `datos_minimos.sql` (usuaria y consulta ficticias) en una base vacía.

GitHub Actions (`.github/workflows/ci.yml`) compila y corre las pruebas .NET, y en un contenedor de SQL Server crea la base con el migrador y corre las 178 pruebas SQL en cada push.

## Cambios en el esquema

1. Escribir la migración numerada (`base-de-datos/NN_migracion_*.sql`), en una sola transacción.
2. Probarla en una base temporal creada con el migrador (`--crear-base`) y aplicándola encima, con todas las pruebas.
3. Aplicarla a la base real con el migrador y volver a correr las pruebas.
4. Reexportar el esquema: `powershell -ExecutionPolicy Bypass -File base-de-datos\mantenimiento\exportar_esquema.ps1`.
5. Verificar que `01_esquema_actual.sql` crea una base igual a la real (misma cantidad de tablas, triggers, claves, permisos, etc.) y que las pruebas pasan sobre ella.
