/*
  Migración 09: auditoría de cobros, ficha del paciente, estudios, facturas y cuestionario v1
  ------------------------------------------------------------------------------------------
  A partir de las respuestas del consultorio:

  1. Auditoría de cobros ("¿quién anuló un cobro?")
     Triggers en Cargo, Pago y PagoCargo que escriben en Auditoria cada alta,
     modificación, anulación o baja, con el usuario, la fecha y la fila antes y
     después (en JSON). Como en los turnos, hay que identificar al usuario con
     sp_set_session_context 'IdUsuario'                          -> error 50007
     La aplicación no puede modificar Auditoria (migración 07): solo se agrega.

  2. Antecedentes permanentes del paciente (AntecedentePaciente)
     Lo que la odontóloga quiere empezar a anotar fuera de una consulta:
     alergias, enfermedades, medicación, observaciones. EsAlerta = se muestra
     siempre al abrir la ficha. No se borran: se dan de baja (FechaBaja).

  3. Estudios: Foto.TipoEstudio y Foto.FechaEstudio
     Los estudios los trae el paciente (unos 25 por paciente), así que importa
     de qué tipo son y de qué fecha, no solo cuándo se cargaron.

  4. Factura de ARCA en el pago
     Se factura todo lo que no es efectivo, desde la página de ARCA. La base
     guarda número, fecha y PDF, y no repite números. vw_TransferenciaSinFactura
     muestra lo que falta facturar.

  5. Paciente: TelefonoLaboral y Empresa (están en la ficha en papel).

  6. Cuestionario médico versión 1
     VersionFormularioMedico.Definicion guarda las preguntas del formulario en
     JSON, así la tablet lo muestra desde la base y cada respuesta queda atada
     al texto exacto que se firmó, incluida la declaración de consentimiento.
     Por eso no hay una tabla aparte de consentimientos: el consentimiento es
     la declaración del cuestionario firmado, y esas filas nunca se borran.
     CuestionarioMedico.Respuestas tiene que ser JSON válido.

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
-- 1. Auditoría de cobros
------------------------------------------------------------------
CREATE TRIGGER TR_Cargo_Auditar
ON Cargo
AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM inserted) AND NOT EXISTS (SELECT 1 FROM deleted)
        RETURN;  -- la sentencia no tocó ninguna fila

    DECLARE @IdUsuario INT = TRY_CAST(SESSION_CONTEXT(N'IdUsuario') AS INT);
    IF @IdUsuario IS NULL
        THROW 50007, 'No se puede registrar un cobro sin identificar al usuario.', 1;

    INSERT INTO Auditoria (IdUsuario, FechaHora, TipoOperacion, Entidad, IdRegistro, ValorAnterior, ValorNuevo)
    SELECT
        @IdUsuario,
        SYSDATETIME(),
        CASE
            WHEN d.IdCargo IS NULL THEN 'Alta'
            WHEN i.IdCargo IS NULL THEN 'Baja'
            WHEN d.Estado <> 'Anulado' AND i.Estado = 'Anulado' THEN 'Anulacion'
            ELSE 'Modificacion'
        END,
        'Cargo',
        COALESCE(i.IdCargo, d.IdCargo),
        (SELECT x.* FROM deleted  x WHERE x.IdCargo = d.IdCargo FOR JSON PATH, WITHOUT_ARRAY_WRAPPER),
        (SELECT x.* FROM inserted x WHERE x.IdCargo = i.IdCargo FOR JSON PATH, WITHOUT_ARRAY_WRAPPER)
    FROM inserted i
    FULL OUTER JOIN deleted d ON d.IdCargo = i.IdCargo;
END;
GO

CREATE TRIGGER TR_Pago_Auditar
ON Pago
AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM inserted) AND NOT EXISTS (SELECT 1 FROM deleted)
        RETURN;

    DECLARE @IdUsuario INT = TRY_CAST(SESSION_CONTEXT(N'IdUsuario') AS INT);
    IF @IdUsuario IS NULL
        THROW 50007, 'No se puede registrar un cobro sin identificar al usuario.', 1;

    INSERT INTO Auditoria (IdUsuario, FechaHora, TipoOperacion, Entidad, IdRegistro, ValorAnterior, ValorNuevo)
    SELECT
        @IdUsuario,
        SYSDATETIME(),
        CASE
            WHEN d.IdPago IS NULL THEN 'Alta'
            WHEN i.IdPago IS NULL THEN 'Baja'
            ELSE 'Modificacion'
        END,
        'Pago',
        COALESCE(i.IdPago, d.IdPago),
        (SELECT x.* FROM deleted  x WHERE x.IdPago = d.IdPago FOR JSON PATH, WITHOUT_ARRAY_WRAPPER),
        (SELECT x.* FROM inserted x WHERE x.IdPago = i.IdPago FOR JSON PATH, WITHOUT_ARRAY_WRAPPER)
    FROM inserted i
    FULL OUTER JOIN deleted d ON d.IdPago = i.IdPago;
END;
GO

CREATE TRIGGER TR_PagoCargo_Auditar
ON PagoCargo
AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT EXISTS (SELECT 1 FROM inserted) AND NOT EXISTS (SELECT 1 FROM deleted)
        RETURN;

    DECLARE @IdUsuario INT = TRY_CAST(SESSION_CONTEXT(N'IdUsuario') AS INT);
    IF @IdUsuario IS NULL
        THROW 50007, 'No se puede registrar un cobro sin identificar al usuario.', 1;

    -- Alta = aplicar un pago a un cargo; Baja = desaplicarlo.
    INSERT INTO Auditoria (IdUsuario, FechaHora, TipoOperacion, Entidad, IdRegistro, ValorAnterior, ValorNuevo)
    SELECT
        @IdUsuario,
        SYSDATETIME(),
        CASE
            WHEN d.IdPagoCargo IS NULL THEN 'Alta'
            WHEN i.IdPagoCargo IS NULL THEN 'Baja'
            ELSE 'Modificacion'
        END,
        'PagoCargo',
        COALESCE(i.IdPagoCargo, d.IdPagoCargo),
        (SELECT x.* FROM deleted  x WHERE x.IdPagoCargo = d.IdPagoCargo FOR JSON PATH, WITHOUT_ARRAY_WRAPPER),
        (SELECT x.* FROM inserted x WHERE x.IdPagoCargo = i.IdPagoCargo FOR JSON PATH, WITHOUT_ARRAY_WRAPPER)
    FROM inserted i
    FULL OUTER JOIN deleted d ON d.IdPagoCargo = i.IdPagoCargo;
END;
GO

------------------------------------------------------------------
-- 2. Antecedentes permanentes del paciente
------------------------------------------------------------------
CREATE TABLE AntecedentePaciente (
    IdAntecedente  INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_AntecedentePaciente PRIMARY KEY,
    IdPaciente     INT NOT NULL CONSTRAINT FK_Antecedente_Paciente REFERENCES Paciente (IdPaciente),
    Tipo           VARCHAR(20) NOT NULL
        CONSTRAINT CK_Antecedente_Tipo CHECK (Tipo IN ('Alergia', 'Enfermedad', 'Medicacion', 'Observacion')),
    Descripcion    NVARCHAR(500) NOT NULL,
    EsAlerta       BIT NOT NULL CONSTRAINT DF_Antecedente_EsAlerta DEFAULT 0,
    FechaRegistro  DATETIME2 NOT NULL CONSTRAINT DF_Antecedente_FechaRegistro DEFAULT SYSDATETIME(),
    IdUsuario      INT NOT NULL CONSTRAINT FK_Antecedente_Usuario REFERENCES Usuario (IdUsuario),
    FechaBaja      DATETIME2 NULL,
    IdUsuarioBaja  INT NULL CONSTRAINT FK_Antecedente_UsuarioBaja REFERENCES Usuario (IdUsuario),
    -- Activo = sin fecha de baja. Una baja siempre dice quién la hizo.
    CONSTRAINT CK_Antecedente_Baja CHECK (
        (FechaBaja IS NULL AND IdUsuarioBaja IS NULL)
        OR (FechaBaja IS NOT NULL AND IdUsuarioBaja IS NOT NULL)
    )
);

CREATE INDEX IX_Antecedente_Paciente ON AntecedentePaciente (IdPaciente) WHERE FechaBaja IS NULL;
GO

------------------------------------------------------------------
-- 3. Tipo y fecha de los estudios
------------------------------------------------------------------
ALTER TABLE Foto ADD
    TipoEstudio  VARCHAR(30) NOT NULL CONSTRAINT DF_Foto_TipoEstudio DEFAULT 'Otro'
        CONSTRAINT CK_Foto_TipoEstudio CHECK (TipoEstudio IN (
            'Intraoral', 'Extraoral', 'Radiografia', 'Panoramica', 'Telerradiografia',
            'Cefalometrico', 'Laminografia', 'Resonancia', 'Espinograma', 'Otro')),
    FechaEstudio DATE NULL;
GO

------------------------------------------------------------------
-- 4. Factura de ARCA en el pago
------------------------------------------------------------------
ALTER TABLE Pago ADD
    NumeroFactura VARCHAR(20) NULL,   -- como figura en ARCA, por ejemplo 00001-00000123
    FechaFactura  DATE NULL,
    RutaFactura   VARCHAR(500) NULL;  -- PDF, fuera de SQL Server como las fotos
GO

-- Número y fecha van juntos; el PDF es opcional pero no sin número.
ALTER TABLE Pago ADD CONSTRAINT CK_Pago_Factura CHECK (
    (NumeroFactura IS NULL AND FechaFactura IS NULL AND RutaFactura IS NULL)
    OR (NumeroFactura IS NOT NULL AND FechaFactura IS NOT NULL)
);

CREATE UNIQUE INDEX UX_Pago_NumeroFactura ON Pago (NumeroFactura) WHERE NumeroFactura IS NOT NULL;
GO

CREATE VIEW vw_TransferenciaSinFactura
AS
SELECT
    pg.IdPago,
    pg.IdPaciente,
    pa.Apellido,
    pa.Nombre,
    pa.Email,               -- la factura se manda respondiendo el mail
    pg.FechaHoraPago,
    pg.Importe
FROM Pago pg
INNER JOIN Paciente pa ON pa.IdPaciente = pg.IdPaciente
WHERE pg.MetodoPago = 'Transferencia'
  AND pg.NumeroFactura IS NULL;
GO

------------------------------------------------------------------
-- 5. Datos de la ficha en papel que faltaban
------------------------------------------------------------------
ALTER TABLE Paciente ADD
    TelefonoLaboral VARCHAR(30) NULL,
    Empresa         VARCHAR(100) NULL;
GO

------------------------------------------------------------------
-- 6. Cuestionario médico versión 1
------------------------------------------------------------------
ALTER TABLE VersionFormularioMedico ADD Definicion NVARCHAR(MAX) NULL
    CONSTRAINT CK_VersionFormulario_DefinicionJson CHECK (Definicion IS NULL OR ISJSON(Definicion) = 1);

ALTER TABLE CuestionarioMedico ADD
    CONSTRAINT CK_Cuestionario_RespuestasJson CHECK (ISJSON(Respuestas) = 1);
GO

-- Las preguntas del formulario en papel, tal cual. Tipos de respuesta:
--   siNo        -> {"respuesta": true}
--   siNoCual    -> {"respuesta": true, "cual": "penicilina"}
--   siNoMeses   -> {"respuesta": true, "meses": 4}
--   marcarVarios-> {"marcadas": ["Diabetes", "Hepatitis"]}
IF NOT EXISTS (SELECT 1 FROM VersionFormularioMedico WHERE NumeroVersion = 1)
    INSERT INTO VersionFormularioMedico (NumeroVersion, RutaArchivo, Estado, Definicion)
    VALUES (1, 'formularios/cuestionario_medico_v1.pdf', 'Vigente', N'{
  "titulo": "Antecedentes de salud",
  "preguntas": [
    { "id": "alergiaMedicamentos", "tipo": "siNoCual",
      "texto": "¿Tuvo alguna vez reacciones alérgicas a algún medicamento como penicilina, sulfas, aspirinas, anestesias, etc.?" },
    { "id": "tratamientoMedico", "tipo": "siNoCual",
      "texto": "¿Está bajo tratamiento médico por alguna enfermedad?" },
    { "id": "sangradoExcesivo", "tipo": "siNo",
      "texto": "Cuando se lastima o se extrae algún diente, ¿le sangra excesivamente y necesita atención para detener el sangrado?" },
    { "id": "afecciones", "tipo": "marcarVarios",
      "texto": "Marque cualquiera de las afecciones que tuviere",
      "opciones": ["Diabetes", "Problemas cardíacos", "Portador de marcapasos u otro tipo de prótesis",
                   "Osteoporosis", "Trastornos gastrointestinales, úlcera, gastritis", "Fiebre reumática",
                   "Epilepsia", "Trastornos psiquiátricos emocionales", "Presión alta", "Presión baja",
                   "Problemas neurológicos", "Problemas renales", "Sinusitis", "Hepatitis", "HIV"] },
    { "id": "adiccionDrogas", "tipo": "siNo",
      "texto": "¿Es o ha sido adicto a alguna droga?" },
    { "id": "medicacionDiaria", "tipo": "siNoCual",
      "texto": "¿Toma algún medicamento en forma diaria (incluyendo los que no se compran con receta)?" },
    { "id": "terapiaRadiante", "tipo": "siNoCual",
      "texto": "¿Ha recibido terapia radiante? Otros (especificar)" },
    { "id": "embarazo", "tipo": "siNoMeses",
      "texto": "¿Está embarazada?" },
    { "id": "malaExperiencia", "tipo": "siNoCual",
      "texto": "¿Tuvo alguna mala experiencia odontológica?" }
  ],
  "declaracion": "Declaro que he contestado todas las preguntas con honestidad, según mi conocimiento y sin mediar estudio alguno. Expreso mi consentimiento para que se realicen las prestaciones y/o tratamientos propuestos por los profesionales. En caso de no continuar los tratamientos indicados en su respectivo tiempo, queda implícita la desvinculación de tales profesionales de todo inconveniente o responsabilidad por las consecuencias de mi decisión."
}');
GO

COMMIT TRANSACTION;
GO
