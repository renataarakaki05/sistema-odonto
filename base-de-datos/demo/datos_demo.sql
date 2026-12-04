-- Datos FICTICIOS para mostrar el sistema: un día de consultorio armado alrededor de la fecha de hoy.
-- Ningún nombre, DNI, teléfono ni dato clínico es de una persona real.
--
-- Lo corre preparar_demo.ps1 sobre una base de demo recién creada, que ya tiene a la odontóloga y a
-- la recepcionista. Se niega a correr sobre una base que no se llame "...Demo..." o que ya tenga pacientes.
--
-- Qué queda armado (las fechas se calculan desde hoy; si no caen martes o jueves se corren al más cercano):
--   - Horario de atención: martes y jueves de 6 a 14, como el consultorio, desde hace tres meses hasta dentro
--     de seis semanas (y también hoy, sea el día que sea, para poder mostrar el día).
--   - Agenda de hoy: dos pacientes ya atendidos (uno sin cobrar), uno que llegó y espera ("Anotar consulta"),
--     y varios turnos más tarde, entre ellos un sobreturno.
--   - Historia: controles mensuales de las últimas semanas, con trabajos, evolución y próximo control.
--   - Cobros: pagos en efectivo y por transferencia, un pago parcial, deuda vencida (Julián Castro: no se le
--     puede dar turno), deuda reciente sin vencer, saldo a favor y una transferencia sin factura.
SET NOCOUNT ON;
SET XACT_ABORT ON;

IF DB_NAME() NOT LIKE N'%Demo%'
    THROW 50900, N'datos_demo.sql solo corre sobre una base de demo (el nombre tiene que contener "Demo").', 1;
IF EXISTS (SELECT 1 FROM Paciente)
    THROW 50901, N'La base ya tiene pacientes: los datos de demo van sobre una base recién creada.', 1;

DECLARE @Odontologa INT = (SELECT TOP 1 IdUsuario FROM Usuario WHERE Rol = 'Odontologa' AND Activo = 1 ORDER BY IdUsuario);
DECLARE @Recepcion  INT = (SELECT TOP 1 IdUsuario FROM Usuario WHERE Rol = 'Recepcionista' AND Activo = 1 ORDER BY IdUsuario);
IF @Odontologa IS NULL OR @Recepcion IS NULL
    THROW 50902, N'Faltan usuarias: primero hay que crear a la odontóloga y a la recepcionista.', 1;

DECLARE @Hoy DATE = CAST(SYSDATETIME() AS DATE);

BEGIN TRANSACTION;

-- Los triggers registran quién hace cada cambio: la carga la hace recepción.
EXEC sp_set_session_context N'IdUsuario', @Recepcion;

------------------------------------------------------------------
-- Pacientes (cada uno con su horario fijo, así sus turnos no se pisan)
------------------------------------------------------------------
CREATE TABLE #Pac (
    N INT PRIMARY KEY, Nombre NVARCHAR(100), Apellido NVARCHAR(100), DNI VARCHAR(20), Nacimiento DATE,
    Telefono VARCHAR(30), Email VARCHAR(150), ObraSocial NVARCHAR(100), Afiliado VARCHAR(50), PlanCob NVARCHAR(100),
    Horario TIME, IdPaciente INT
);
INSERT INTO #Pac (N, Nombre, Apellido, DNI, Nacimiento, Telefono, Email, ObraSocial, Afiliado, PlanCob, Horario) VALUES
 (1,  N'Valentina', N'Sosa',      '90000001', DATEADD(YEAR, -14, @Hoy), '11 0000-0001', 'valentina.sosa@ejemplo.com', N'Medifé',        'DEMO-0001', N'Plata 460', '07:00'),
 (2,  N'Tomás',     N'Herrera',   '90000002', DATEADD(YEAR, -12, @Hoy), '11 0000-0002', NULL,                         N'Galeno',        'DEMO-0002', N'Oro',       '07:30'),
 (3,  N'Martina',   N'López',     '90000003', DATEADD(YEAR, -16, @Hoy), '11 0000-0003', 'martina.lopez@ejemplo.com',  N'OSDE',          'DEMO-0003', N'210',       '08:00'),
 (4,  N'Julián',    N'Castro',    '90000004', DATEADD(YEAR, -35, @Hoy), '11 0000-0004', 'julian.castro@ejemplo.com',  NULL,             NULL,        NULL,         '08:30'),
 (5,  N'Camila',    N'Benítez',   '90000005', DATEADD(YEAR, -28, @Hoy), '11 0000-0005', 'camila.benitez@ejemplo.com', N'Swiss Medical', 'DEMO-0005', N'SMG20',     '09:00'),
 (6,  N'Mateo',     N'Romero',    '90000006', DATEADD(YEAR, -10, @Hoy), '11 0000-0006', NULL,                         N'Medifé',        'DEMO-0006', N'Oro',       '09:30'),
 (7,  N'Sofía',     N'Medina',    '90000007', DATEADD(YEAR, -22, @Hoy), '11 0000-0007', 'sofia.medina@ejemplo.com',   NULL,             NULL,        NULL,         '10:00'),
 (8,  N'Lucas',     N'Giménez',   '90000008', DATEADD(YEAR, -40, @Hoy), '11 0000-0008', 'lucas.gimenez@ejemplo.com',  NULL,             NULL,        NULL,         '10:30'),
 (9,  N'Paula',     N'Acosta',    '90000009', DATEADD(YEAR, -17, @Hoy), '11 0000-0009', NULL,                         N'Galeno',        'DEMO-0009', N'Plata',     '11:00'),
 (10, N'Bruno',     N'Pereyra',   '90000010', DATEADD(YEAR, -13, @Hoy), '11 0000-0010', NULL,                         N'OSDE',          'DEMO-0010', N'310',       '11:30'),
 (11, N'Lara',      N'Domínguez', '90000011', DATEADD(YEAR, -30, @Hoy), '11 0000-0011', 'lara.dominguez@ejemplo.com', NULL,             NULL,        NULL,         '12:00'),
 (12, N'Nicolás',   N'Ruiz',      '90000012', DATEADD(YEAR, -9,  @Hoy), '11 0000-0012', NULL,                         N'Medifé',        'DEMO-0012', N'Bronce 270','12:30');

-- Las obras sociales y los planes de Galeno y Medifé los carga la migración 15; los de OSDE y Swiss
-- Medical todavía no los mandó el consultorio, así que para la demo se agregan los que usan estos pacientes.
INSERT INTO PlanObraSocial (IdObraSocial, Nombre)
SELECT DISTINCT o.IdObraSocial, p.PlanCob
FROM #Pac p JOIN ObraSocial o ON o.Nombre = p.ObraSocial
WHERE p.PlanCob IS NOT NULL
  AND NOT EXISTS (SELECT 1 FROM PlanObraSocial x WHERE x.IdObraSocial = o.IdObraSocial AND x.Nombre = p.PlanCob);

INSERT INTO Paciente (Nombre, Apellido, DNI, FechaNacimiento, Telefono, Email, IdObraSocial, NumeroAfiliado, IdPlan, Localidad)
-- Se corre el cumpleaños entre 40 y 359 días para atrás: la edad no cambia y no cumplen todos hoy.
SELECT p.Nombre, p.Apellido, p.DNI, DATEADD(DAY, -(p.N * 29 + 11), p.Nacimiento), p.Telefono, p.Email, o.IdObraSocial, p.Afiliado, pl.IdPlan, N'Localidad Demo'
FROM #Pac p
LEFT JOIN ObraSocial o ON o.Nombre = p.ObraSocial
LEFT JOIN PlanObraSocial pl ON pl.IdObraSocial = o.IdObraSocial AND pl.Nombre = p.PlanCob
ORDER BY p.N;

UPDATE p SET IdPaciente = x.IdPaciente FROM #Pac p JOIN Paciente x ON x.DNI = p.DNI;

INSERT INTO AntecedentePaciente (IdPaciente, Tipo, Descripcion, EsAlerta, IdUsuario, FechaRegistro)
SELECT p.IdPaciente, a.Tipo, a.Descripcion, a.EsAlerta, @Recepcion, DATEADD(DAY, -90, SYSDATETIME())
FROM (VALUES
    (1, 'Alergia',     N'Penicilina',                    1),
    (8, 'Alergia',     N'Látex',                         1),
    (8, 'Medicacion',  N'Anticoagulantes (acenocumarol)', 1),
    (5, 'Enfermedad',  N'Asma leve',                     0),
    (3, 'Observacion', N'Prefiere turnos después del colegio', 0)
) a (N, Tipo, Descripcion, EsAlerta)
JOIN #Pac p ON p.N = a.N;

------------------------------------------------------------------
-- Horario de atención
------------------------------------------------------------------
;WITH Dias AS (
    SELECT TOP (141) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 101 AS D   -- de -100 a +40
    FROM sys.all_objects
),
Fechas AS (
    SELECT CAST(DATEADD(DAY, D, @Hoy) AS DATETIME2) AS Fecha, D FROM Dias
)
INSERT INTO Disponibilidad (IdOdontologa, IdUsuarioCreador, FechaHoraInicio, FechaHoraFin, Estado)
SELECT @Odontologa, @Recepcion, DATEADD(HOUR, 6, f.Fecha), DATEADD(HOUR, 14, f.Fecha), 'Disponible'
FROM Fechas f
WHERE DATEDIFF(DAY, '19000101', f.Fecha) % 7 IN (1, 3)   -- 1900-01-01 fue lunes: 1 = martes, 3 = jueves
   OR f.D = 0;

-- Cuántos días correr una fecha para que caiga martes o jueves, según el día de la semana (0 = lunes):
-- Atras para el pasado, Adelante para el futuro.
CREATE TABLE #Correr (DiaSemana INT PRIMARY KEY, Atras INT, Adelante INT);
INSERT INTO #Correr VALUES (0, -4, 1), (1, 0, 0), (2, -1, 1), (3, 0, 0), (4, -1, 4), (5, -2, 3), (6, -3, 2);

------------------------------------------------------------------
-- Turnos y lo que pasó en cada uno
------------------------------------------------------------------
-- Dias: desde hoy (negativo = pasado). Asistencia: Presente, Ausente, Tardanza o Pendiente.
-- Trabajos separados por "|". Importe NULL = no se generó cargo (SinCargo dice por qué, o queda "sin cobrar").
-- Pagado: cuánto pagó; si paga de más, el resto queda a favor. ConFactura solo importa en transferencias.
CREATE TABLE #Visita (
    Id INT IDENTITY PRIMARY KEY, N INT, Dias INT, Asistencia VARCHAR(20) DEFAULT 'Pendiente',
    Cancelado NVARCHAR(200), Sobreturno BIT DEFAULT 0, Motivo NVARCHAR(500), Trabajos NVARCHAR(1000), Evolucion NVARCHAR(1000),
    ProximoDias INT, NotaProximo NVARCHAR(500), Importe DECIMAL(12, 2), SinCargo NVARCHAR(200),
    Pagado DECIMAL(12, 2), Metodo VARCHAR(20), ConFactura BIT DEFAULT 1,
    Fecha DATETIME2, IdTurno INT
);

INSERT INTO #Visita (N, Dias, Asistencia, Motivo, Trabajos, Evolucion, ProximoDias, NotaProximo, Importe, SinCargo, Pagado, Metodo, ConFactura) VALUES
 -- Valentina (Medifé Plata: paga los controles en el consultorio)
 (1, -63, 'Presente', N'Control mensual', N'Control de aparatología fija|Cambio de ligaduras', N'Buena higiene. Sin molestias.', -35, NULL, 35000, NULL, 35000, 'Efectivo', 1),
 (1, -35, 'Presente', N'Control mensual', N'Cambio de arco superior 0.016 NiTi|Cambio de ligaduras', N'Leve gingivitis en sector anterior: se refuerza técnica de cepillado.', -7, NULL, 35000, NULL, 35000, 'Transferencia', 1),
 (1, -7,  'Presente', N'Control mensual', N'Control de aparatología fija|Recementado de bracket 2.2', N'Bracket despegado por alimento duro. Se indica dieta blanda.', 0, N'Traer cepillo interdental', 35000, NULL, 35000, 'Efectivo', 1),
 -- Tomás (Galeno Oro: lo cubre la obra social)
 (2, -56, 'Presente', N'Control de placa', N'Activación de placa superior', N'Usa la placa todas las noches.', -28, NULL, NULL, N'Cubre Galeno (plan Oro)', NULL, NULL, 1),
 (2, -28, 'Presente', N'Control de placa', N'Activación de placa superior|Ajuste de ganchos', N'Buena evolución de la expansión.', 0, NULL, NULL, N'Cubre Galeno (plan Oro)', NULL, NULL, 1),
 -- Martina (OSDE)
 (3, -42, 'Presente', N'Control mensual', N'Cambio de arco inferior 0.018 NiTi|Cambio de ligaduras', N'Alineación inferior casi completa.', 7, N'Evaluar elásticos intermaxilares', NULL, N'Cubre OSDE', NULL, NULL, 1),
 (3, -14, 'Presente', N'Control mensual', N'Cambio de ligaduras', N'Sin novedades.', 7, N'Evaluar elásticos intermaxilares', NULL, N'Cubre OSDE', NULL, NULL, 1),
 -- Julián (particular): pagó la primera, de la colocación pagó una parte y debe el resto hace más de 3 días
 (4, -48, 'Presente', N'Primera consulta', N'Evaluación y diagnóstico|Toma de impresiones', N'Apiñamiento moderado superior e inferior. Se propone ortodoncia fija.', NULL, NULL, 45000, NULL, 45000, 'Efectivo', 1),
 (4, -20, 'Presente', N'Colocación de aparatología', N'Colocación de brackets superiores|Colocación de brackets inferiores', N'Se entregan indicaciones de higiene y dieta.', NULL, NULL, 250000, NULL, 100000, 'Transferencia', 1),
 -- Camila (Swiss Medical: paga un copago)
 (5, -49, 'Presente', N'Control mensual', N'Control de aparatología fija|Cambio de ligaduras', N'Evolución favorable.', -21, NULL, 15000, NULL, 15000, 'Transferencia', 1),
 (5, -21, 'Presente', N'Control mensual', N'Cambio de arco superior 0.018 acero', N'Se cierra espacio en sector anterior.', 0, NULL, 15000, NULL, 15000, 'Transferencia', 1),
 -- Mateo (Medifé Oro, ortopedia)
 (6, -45, 'Presente', N'Control de ortopedia', N'Activación de disyuntor', N'Se indican 2 activaciones semanales en casa.', 7, NULL, NULL, N'Cubre Medifé (plan Oro)', NULL, NULL, 1),
 (6, -17, 'Presente', N'Control de ortopedia', N'Control de disyuntor', N'Expansión lograda. Se deja de activar.', 7, N'Retirar disyuntor', NULL, N'Cubre Medifé (plan Oro)', NULL, NULL, 1),
 -- Sofía (particular): pagó de más por transferencia, le queda saldo a favor
 (7, -30, 'Presente', N'Control mensual', N'Cambio de ligaduras|Control de contención', N'Contención en buen estado.', NULL, NULL, 35000, NULL, 50000, 'Transferencia', 1),
 -- Lucas (particular): debe la consulta de hace 2 días (todavía no vencida)
 (8, -40, 'Presente', N'Control mensual', N'Control de aparatología fija', N'Sin novedades.', -2, NULL, 40000, NULL, 40000, 'Efectivo', 1),
 (8, -2,  'Presente', N'Control mensual', N'Cambio de arco superior 0.016 NiTi|Cambio de ligaduras', N'Molestia leve esperable tras el cambio de arco.', 26, NULL, 40000, NULL, 0, NULL, 1),
 -- Paula (Galeno Plata: paga una parte)
 (9, -38, 'Presente', N'Control mensual', N'Cambio de ligaduras', N'Buena higiene.', 10, NULL, 20000, NULL, 20000, 'Efectivo', 1),
 -- Bruno (OSDE): faltó al último turno
 (10, -42, 'Presente', N'Control mensual', N'Cambio de arco inferior 0.016 NiTi', N'Sin novedades.', -14, NULL, NULL, N'Cubre OSDE', NULL, NULL, 1),
 -- Lara (particular): pagó por transferencia y todavía no se le hizo la factura
 (11, -9, 'Presente', N'Control de contención', N'Control de contención|Ajuste de placa de contención', N'Estable.', 82, N'Control semestral de contención', 35000, NULL, 35000, 'Transferencia', 0),
 -- HOY: dos atendidos (Valentina queda sin cobrar), Camila llegó y espera
 (2, 0, 'Presente', N'Control de placa', N'Activación de placa superior', N'Se completa la expansión. Próximo paso: aparatología fija.', 28, N'Toma de impresiones', NULL, N'Cubre Galeno (plan Oro)', NULL, NULL, 1),
 (1, 0, 'Presente', N'Control mensual', N'Control de aparatología fija|Cambio de ligaduras', N'Bracket 2.2 en su lugar. Buena higiene.', 28, NULL, NULL, NULL, NULL, NULL, 1);

-- Turnos sin consulta: el que faltó, los de hoy que esperan y los próximos.
INSERT INTO #Visita (N, Dias, Asistencia, Cancelado, Sobreturno) VALUES
 (10, -14, 'Ausente',   NULL, 0),
 (5,   0,  'Presente',  NULL, 0),   -- llegó: "Anotar consulta"
 (3,   0,  'Pendiente', NULL, 0),
 (8,   0,  'Pendiente', NULL, 0),
 (12,  0,  'Pendiente', NULL, 0),   -- paciente nuevo
 (11,  0,  'Pendiente', NULL, 1),   -- sobreturno, comparte horario con Nicolás
 (9,   3,  'Pendiente', N'Viaja por vacaciones; pidió reprogramar', 0),
 (3,   7,  'Pendiente', NULL, 0),
 (6,   7,  'Pendiente', NULL, 0),
 (10,  8,  'Pendiente', NULL, 0),
 (9,  10,  'Pendiente', NULL, 0),
 (1,  28,  'Pendiente', NULL, 0),
 (2,  28,  'Pendiente', NULL, 0);

-- Fecha y hora de cada turno: el horario del paciente (el sobreturno, el de Nicolás), corrido a martes o jueves.
UPDATE v SET Fecha = DATEADD(MINUTE, DATEDIFF(MINUTE, '00:00', h.Horario), CAST(f.Dia AS DATETIME2))
FROM #Visita v
CROSS APPLY (SELECT DATEADD(DAY, v.Dias, @Hoy) AS Base) b
JOIN #Correr c ON c.DiaSemana = DATEDIFF(DAY, '19000101', b.Base) % 7
CROSS APPLY (SELECT CASE
        WHEN v.Dias = 0 THEN b.Base
        WHEN v.Dias < 0 THEN DATEADD(DAY, c.Atras, b.Base)
        ELSE DATEADD(DAY, c.Adelante, b.Base)
    END AS Dia) f
CROSS APPLY (SELECT p.Horario FROM #Pac p WHERE p.N = CASE WHEN v.Sobreturno = 1 THEN 12 ELSE v.N END) h;

-- Los turnos van primero: la base no deja dar turno a quien ya tiene deuda vencida.
DECLARE @Id INT, @Paciente INT, @Fecha DATETIME2, @Asistencia VARCHAR(20), @Cancelado NVARCHAR(200),
        @Sobreturno BIT, @ConConsulta BIT;
DECLARE turnos CURSOR LOCAL FAST_FORWARD FOR
    SELECT v.Id, p.IdPaciente, v.Fecha, v.Asistencia, v.Cancelado, v.Sobreturno, IIF(v.Motivo IS NULL, 0, 1)
    FROM #Visita v JOIN #Pac p ON p.N = v.N ORDER BY v.Fecha, v.Sobreturno;
OPEN turnos;
FETCH NEXT FROM turnos INTO @Id, @Paciente, @Fecha, @Asistencia, @Cancelado, @Sobreturno, @ConConsulta;
WHILE @@FETCH_STATUS = 0
BEGIN
    INSERT INTO Turno (IdPaciente, IdOdontologa, FechaHoraInicio, FechaHoraFin, EstadoTurno, EstadoAsistencia,
                       HoraLlegada, IdUsuarioRegistroLlegada, ConsultaRealizada, IdUsuarioConfirmaConsulta,
                       FechaHoraConfirmacionConsulta, MotivoCancelacion, EsSobreturno)
    VALUES (@Paciente, @Odontologa, @Fecha, DATEADD(MINUTE, 30, @Fecha),
            IIF(@Cancelado IS NULL, 'Reservado', 'Cancelado'), @Asistencia,
            IIF(@Asistencia IN ('Presente', 'Tardanza'), DATEADD(MINUTE, -5, @Fecha), NULL),
            IIF(@Asistencia IN ('Presente', 'Tardanza'), @Recepcion, NULL),
            IIF(@ConConsulta = 1, 1, NULL),
            IIF(@ConConsulta = 1, @Odontologa, NULL),
            IIF(@ConConsulta = 1, DATEADD(MINUTE, 30, @Fecha), NULL),
            @Cancelado, @Sobreturno);
    UPDATE #Visita SET IdTurno = SCOPE_IDENTITY() WHERE Id = @Id;
    FETCH NEXT FROM turnos INTO @Id, @Paciente, @Fecha, @Asistencia, @Cancelado, @Sobreturno, @ConConsulta;
END;
CLOSE turnos;
DEALLOCATE turnos;

------------------------------------------------------------------
-- Consultas, cargos y pagos
------------------------------------------------------------------
DECLARE @Turno INT, @Motivo NVARCHAR(500), @Trabajos NVARCHAR(1000), @Evolucion NVARCHAR(1000), @ProximoDias INT,
        @NotaProximo NVARCHAR(500), @Importe DECIMAL(12, 2), @SinCargo NVARCHAR(200), @Pagado DECIMAL(12, 2),
        @Metodo VARCHAR(20), @ConFactura BIT, @Consulta INT, @Cargo INT, @Pago INT, @NumeroFactura INT = 1500;
DECLARE consultas CURSOR LOCAL FAST_FORWARD FOR
    SELECT p.IdPaciente, v.IdTurno, v.Fecha, v.Motivo, v.Trabajos, v.Evolucion, v.ProximoDias, v.NotaProximo,
           v.Importe, v.SinCargo, v.Pagado, v.Metodo, v.ConFactura
    FROM #Visita v JOIN #Pac p ON p.N = v.N WHERE v.Motivo IS NOT NULL ORDER BY v.Fecha;
OPEN consultas;
FETCH NEXT FROM consultas INTO @Paciente, @Turno, @Fecha, @Motivo, @Trabajos, @Evolucion, @ProximoDias, @NotaProximo,
                               @Importe, @SinCargo, @Pagado, @Metodo, @ConFactura;
WHILE @@FETCH_STATUS = 0
BEGIN
    -- La anota la odontóloga al terminar el turno. La base no deja agregar trabajos a una consulta de un día
    -- anterior, así que se anota hoy y después se le pone su fecha real de registro (solo para la demo).
    INSERT INTO Consulta (IdPaciente, IdOdontologa, IdTurno, FechaHoraConsulta, Motivo, EvolucionClinica,
                          FechaProximoControl, ObservacionesProximoControl, IdUsuarioRegistro, FechaHoraRegistro,
                          SinCargo, MotivoSinCargo)
    VALUES (@Paciente, @Odontologa, @Turno, @Fecha, @Motivo, @Evolucion,
            -- el próximo control cae martes o jueves
            CASE WHEN @ProximoDias IS NULL THEN NULL
                 ELSE (SELECT DATEADD(DAY, c.Adelante, d.Dia)
                       FROM (SELECT DATEADD(DAY, @ProximoDias, @Hoy) AS Dia) d
                       JOIN #Correr c ON c.DiaSemana = DATEDIFF(DAY, '19000101', d.Dia) % 7) END,
            @NotaProximo, @Odontologa, SYSDATETIME(),
            IIF(@SinCargo IS NULL, 0, 1), @SinCargo);
    SET @Consulta = SCOPE_IDENTITY();

    INSERT INTO Procedimiento (IdConsulta, Descripcion)
    SELECT @Consulta, LTRIM(RTRIM(value)) FROM STRING_SPLIT(@Trabajos, '|', 1) ORDER BY ordinal;

    UPDATE Consulta SET FechaHoraRegistro = DATEADD(MINUTE, 30, @Fecha) WHERE IdConsulta = @Consulta;

    -- Recepción genera el cargo desde la consulta y cobra lo que el paciente paga.
    IF @Importe IS NOT NULL
    BEGIN
        INSERT INTO Cargo (IdPaciente, IdConsulta, IdUsuarioCreador, Descripcion, Importe, FechaCargo)
        VALUES (@Paciente, @Consulta, @Recepcion, REPLACE(@Trabajos, '|', ', '), @Importe, DATEADD(MINUTE, 35, @Fecha));
        SET @Cargo = SCOPE_IDENTITY();

        IF @Pagado > 0
        BEGIN
            SET @NumeroFactura += 1;
            INSERT INTO Pago (IdPaciente, IdUsuario, FechaHoraPago, Importe, MetodoPago, NumeroFactura, FechaFactura)
            VALUES (@Paciente, @Recepcion, DATEADD(MINUTE, 40, @Fecha), @Pagado, @Metodo,
                    IIF(@Metodo = 'Transferencia' AND @ConFactura = 1, CONCAT('0003-0000', @NumeroFactura), NULL),
                    IIF(@Metodo = 'Transferencia' AND @ConFactura = 1, CAST(@Fecha AS DATE), NULL));
            SET @Pago = SCOPE_IDENTITY();
            INSERT INTO PagoCargo (IdPago, IdCargo, ImporteAplicado)
            VALUES (@Pago, @Cargo, IIF(@Pagado < @Importe, @Pagado, @Importe));
        END;
    END;

    FETCH NEXT FROM consultas INTO @Paciente, @Turno, @Fecha, @Motivo, @Trabajos, @Evolucion, @ProximoDias, @NotaProximo,
                                   @Importe, @SinCargo, @Pagado, @Metodo, @ConFactura;
END;
CLOSE consultas;
DEALLOCATE consultas;

-- Recepción llamó a Julián por la deuda.
INSERT INTO ContactoDeuda (IdPaciente, IdUsuario, FechaHora, MedioContacto, Resultado)
SELECT IdPaciente, @Recepcion, DATEADD(HOUR, 11, CAST(DATEADD(DAY, -5, @Hoy) AS DATETIME2)), 'Telefono', N'Dice que paga a fin de mes'
FROM #Pac WHERE N = 4;

COMMIT;

EXEC sp_set_session_context N'IdUsuario', NULL;

SELECT
    (SELECT COUNT(*) FROM Paciente) AS Pacientes,
    (SELECT COUNT(*) FROM Turno WHERE CAST(FechaHoraInicio AS DATE) = @Hoy) AS TurnosHoy,
    (SELECT COUNT(*) FROM Consulta) AS Consultas,
    (SELECT COUNT(*) FROM vw_AlertaDeuda) AS ConDeudaVencida;
