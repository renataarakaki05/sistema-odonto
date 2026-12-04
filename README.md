# Sistema de gestión odontológica

Sistema para un consultorio odontológico/ortodóntico chico (una odontóloga y una recepcionista) que reemplaza las fichas en papel y la agenda en Google Calendar. Centraliza pacientes, historia clínica, cuestionarios médicos, turnos, consultas, procedimientos, cobros, deudas y comprobantes.

> Proyecto en desarrollo. La base de datos está construida y probada; el backend (ASP.NET Core) y el frontend (React + TypeScript) están en su estructura inicial. Se va a publicar en Azure.

## Funcionalidades previstas

- **Pacientes:** datos personales y de contacto, obra social, fotos y documentación.
- **Historia clínica:** cuestionarios médicos versionados (una actualización nunca pisa la anterior), antecedentes permanentes (alergias, medicación), odontograma (rojo = a realizar, azul = realizado) e historial cronológico de consultas.
- **Turnos:** agenda por disponibilidad de la odontóloga, duración por defecto de 30 minutos, sin superposiciones e historial de cambios.
- **Asistencia:** la llegada del paciente (Presente / Tardanza / Ausente) se registra aparte de la confirmación de la atención por parte de la odontóloga.
- **Consultas:** procedimientos, observaciones, fotos y firma del paciente.
- **Cobros:** cargos y pagos independientes, pagos parciales aplicados a uno o varios cargos, saldos y alertas de deuda.
- **Obras sociales:** obras sociales con sus planes (y la edad que cubre cada uno), prácticas y listas de valores con fecha de vigencia. La planilla de Excel que manda la obra social (por ejemplo, Galeno) se importa directo; las demás se cargan a mano o copiando la lista anterior.
- **Usuarios:** permisos por rol (odontóloga / recepcionista) y auditoría.
- **Cobros y deudas (hecho):** cuenta en la ficha con cargos y pagos, reparto manual de cada pago entre cargos con saldo a favor, anulación con motivo, deudores con deuda vencida, contactos de cobranza y transferencias pendientes de factura.
- **Consultas (hecho):** se anotan desde el turno al que el paciente llegó (motivo, trabajos, evolución y próximo control), se corrigen solo el mismo día y después reciben aclaraciones; recepción genera el cargo desde la consulta o marca que no se cobra.
- **Agenda (hecho):** semana con horarios libres, horarios de atención y bloqueos, turnos y sobreturnos, reprogramar, cancelar con motivo, llegada y confirmación de la atención.
- **Pacientes (hecho):** búsqueda sin acentos, alta y edición con validaciones, antecedentes con alertas destacadas y deuda visible en la ficha.
- **Ingreso seguro (hecho):** email y contraseña (sin código del teléfono, por decisión del cliente), bloqueo por intentos fallidos, límite de pedidos por IP y sesión en cookie protegida.

## Tecnologías

- Backend: C# / ASP.NET Core (.NET 10), en capas: Api, Aplicación, Dominio, Infraestructura
- Frontend: React + TypeScript (Vite), pruebas con Vitest y Testing Library
- Migraciones: DbUp, con los mismos scripts numerados de `base-de-datos/`
- CI: GitHub Actions compila, corre las pruebas .NET y crea la base en un contenedor de SQL Server para correr las pruebas SQL
- SQL Server Express + SQL Server Management Studio
- PowerShell + Programador de tareas de Windows: backups diarios verificados (Express no trae SQL Server Agent)
- Seguridad: la aplicación usa un rol con permisos mínimos (no puede borrar historia, tocar la auditoría ni cambiar la estructura)
- T-SQL: restricciones, claves foráneas (incluidas compuestas, para que una foto o un cargo no apunten a la consulta de otro paciente) y triggers para las reglas de negocio

## Estructura

```
src/
  SistemaOdonto.Api              API web (ASP.NET Core)
  SistemaOdonto.Aplicacion       Casos de uso
  SistemaOdonto.Dominio          Entidades y reglas
  SistemaOdonto.Infraestructura  Acceso a datos y servicios externos
  SistemaOdonto.Migrador         Crea la base o aplica las migraciones pendientes (DbUp)
tests/
  SistemaOdonto.Pruebas          Pruebas unitarias .NET (xUnit)
  SistemaOdonto.Pruebas.Integracion  API completa contra una base de prueba
frontend/                        Aplicación web (React + TypeScript)
.github/workflows/ci.yml         Integración continua
base-de-datos/
  01_esquema_actual.sql   Esquema completo y vigente: 29 tablas, restricciones y triggers
  NN_migracion_*.sql      Cambios aplicados sobre la base, en orden (ya incluidos en 01)
  pruebas/                178 pruebas: turnos, disponibilidad, pagos, deudas, consultas, historia clínica, permisos, auditoría, odontograma y obras sociales (no dejan datos)
  mantenimiento/          Backups programados, prueba de restauración, usuario de la aplicación, exportación del esquema
  demo/                   Base de demostración con pacientes y un día de consultorio ficticios
docs/
  diagnostico-inicial.md  Estado de la base y reglas pendientes
  resultados-pruebas.md   Qué controla hoy la base y qué falta
  operacion.md            Backups, permisos de la aplicación y cómo se cambia el esquema
```

## Cómo levantar la aplicación

```powershell
dotnet run --project src/SistemaOdonto.Api --launch-profile http   # API en http://localhost:5264
cd frontend; npm install; npm run dev                                # http://localhost:5173
```

En desarrollo, Vite redirige `/api` a la API, así que ambos se ven como un mismo sitio. Para entrar hace falta crear una usuaria ([docs/operacion.md](docs/operacion.md#usuarias-e-inicio-de-sesión)).

## Demo con datos ficticios

Para mostrar el sistema sin datos reales hay una base aparte, `SistemaOdontologico_Demo`:

```powershell
.\base-de-datos\demo\preparar_demo.ps1      # crea la base, las dos usuarias (pide sus contraseñas) y los datos
.\base-de-datos\demo\iniciar_demo.ps1       # abre la API y la pantalla contra la base de demo
```

Se ingresa como `odontologa@ejemplo.com` o `recepcion@ejemplo.com`, con la contraseña elegida al prepararla. La demo trae:
- el horario del consultorio (martes y jueves de 6 a 14) y la agenda de hoy: pacientes atendidos, uno que llegó y espera su consulta, y un sobreturno;
- controles de los últimos meses;
- pagos parciales, una deuda vencida (a ese paciente no se le puede dar turno), saldo a favor y una transferencia sin factura.

Las fechas se calculan desde el día en que se arma. Para repetir la demo desde cero, usar `preparar_demo.ps1 -Reemplazar`. Los scripts se niegan a tocar una base que no se llame "...Demo...".

## Cómo crear la base

Con el migrador (crea la base si no existe y la deja al día):

```powershell
dotnet run --project src/SistemaOdonto.Migrador -- --crear-base --cadena "Server=.\SQLEXPRESS;Database=SistemaOdontologico;Integrated Security=true;TrustServerCertificate=true"
```

O a mano: abrir `base-de-datos/01_esquema_actual.sql` en SSMS y ejecutarlo. Detalles en [docs/operacion.md](docs/operacion.md).

Los turnos se crean con el procedimiento `usp_CrearTurno`, que les da 30 minutos de duración si no se indica otra:

```sql
EXEC usp_CrearTurno @IdPaciente = 1, @IdOdontologa = 1, @FechaHoraInicio = '2030-01-07 10:00';

-- Cementado de brackets (1 hora) y un sobreturno en el mismo horario
EXEC usp_CrearTurno @IdPaciente = 2, @IdOdontologa = 1, @FechaHoraInicio = '2030-01-07 11:00', @DuracionMinutos = 60;
EXEC usp_CrearTurno @IdPaciente = 3, @IdOdontologa = 1, @FechaHoraInicio = '2030-01-07 11:00', @EsSobreturno = 1;
```

Un paciente con deuda vencida (más de 3 días) no puede recibir turnos nuevos hasta cancelarla.

Las deudas se consultan con vistas, siempre calculadas a partir de cargos y pagos:

```sql
SELECT * FROM vw_DeudaPaciente;   -- quién debe y cuánto
SELECT * FROM vw_AlertaDeuda;     -- deudas con más de 3 días
```

Para insertar o modificar turnos, cargos o pagos, o cambiar la disponibilidad cuando afecta turnos, hay que identificar antes al usuario, porque el historial y la auditoría lo registran:

```sql
EXEC sp_set_session_context 'IdUsuario', 1;
```
