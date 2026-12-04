/*
  Migración 15: obras sociales, planes y aranceles
  ------------------------------------------------
  Sprint 2, parte 1. Hasta ahora la obra social y el plan del paciente eran texto
  libre ("Medife", "Medifé", "MEDIFE plata"): no se podía saber qué arancel le
  corresponde a cada uno ni agruparlos para liquidar.

  Lo que sale de las listas que mandó el consultorio (Galeno y Medifé, 11/2026):
    - Cada obra social tiene su propio catálogo de prácticas con código
      ("06.03.01 Cuota 1 - Ortodoncia Fija"). El mismo código en dos obras
      sociales es otra práctica.
    - Lo que paga cada práctica depende del plan (Galeno: Azul/Blanco y Oro/Plata
      pagan igual, Azul 200 y Plata 250 no).
    - Los valores cambian seguido (inflación): llega una lista nueva con su fecha
      de vigencia. Las anteriores se guardan, para liquidar cada mes con los
      valores de ese mes.
    - Algunas obras sociales cubren ortodoncia solo hasta cierta edad (Medifé: de
      8 a 18; Platinum hasta 25).

  Tablas nuevas:
    ObraSocial      OSDE, Swiss Medical, Galeno, Medifé...
    PlanObraSocial  planes de cada una, con la edad de cobertura si la hay.
    Prestacion      catálogo de prácticas de cada obra social (código y detalle).
    ListaArancel    una lista de valores de una obra social, con su vigencia.
    Arancel         cuánto paga una práctica, en un plan, según una lista.

  Que una práctica, un plan y una lista sean de la misma obra social se controla
  con claves foráneas compuestas, sin triggers (como en la migración 06).

  Paciente: ObraSocial y PlanCobertura (texto) pasan a IdObraSocial e IdPlan.
  Los textos que ya había se convierten en obras sociales y planes, y se borran
  las columnas viejas. NumeroAfiliado queda como estaba.

  Los VALORES de los aranceles no van en este script: el repositorio es público.
  Se cargan desde la aplicación.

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

CREATE TABLE ObraSocial (
    IdObraSocial INT IDENTITY(1,1) NOT NULL PRIMARY KEY,
    Nombre       NVARCHAR(100) NOT NULL,
    Activa       BIT NOT NULL CONSTRAINT DF_ObraSocial_Activa DEFAULT 1,
    CONSTRAINT UQ_ObraSocial_Nombre UNIQUE (Nombre),
    CONSTRAINT CK_ObraSocial_Nombre CHECK (LEN(LTRIM(RTRIM(Nombre))) > 0)
);

CREATE TABLE PlanObraSocial (
    IdPlan       INT IDENTITY(1,1) NOT NULL PRIMARY KEY,
    IdObraSocial INT NOT NULL CONSTRAINT FK_PlanObraSocial_ObraSocial REFERENCES ObraSocial (IdObraSocial),
    Nombre       NVARCHAR(100) NOT NULL,
    -- Edades (inclusive) en las que el plan cubre ortodoncia; NULL = sin límite.
    EdadMinima   TINYINT NULL,
    EdadMaxima   TINYINT NULL,
    Activo       BIT NOT NULL CONSTRAINT DF_PlanObraSocial_Activo DEFAULT 1,
    CONSTRAINT UQ_PlanObraSocial_Nombre UNIQUE (IdObraSocial, Nombre),
    -- Para las claves compuestas: el plan junto con su obra social.
    CONSTRAINT UQ_PlanObraSocial_Obra UNIQUE (IdPlan, IdObraSocial),
    CONSTRAINT CK_PlanObraSocial_Nombre CHECK (LEN(LTRIM(RTRIM(Nombre))) > 0),
    CONSTRAINT CK_PlanObraSocial_Edades CHECK (EdadMinima IS NULL OR EdadMaxima IS NULL OR EdadMinima <= EdadMaxima)
);

CREATE TABLE Prestacion (
    IdPrestacion INT IDENTITY(1,1) NOT NULL PRIMARY KEY,
    IdObraSocial INT NOT NULL CONSTRAINT FK_Prestacion_ObraSocial REFERENCES ObraSocial (IdObraSocial),
    Codigo       VARCHAR(20) NOT NULL,
    Descripcion  NVARCHAR(200) NOT NULL,
    Activa       BIT NOT NULL CONSTRAINT DF_Prestacion_Activa DEFAULT 1,
    CONSTRAINT UQ_Prestacion_Codigo UNIQUE (IdObraSocial, Codigo),
    CONSTRAINT UQ_Prestacion_Obra UNIQUE (IdPrestacion, IdObraSocial),
    CONSTRAINT CK_Prestacion_Codigo CHECK (LEN(LTRIM(RTRIM(Codigo))) > 0),
    CONSTRAINT CK_Prestacion_Descripcion CHECK (LEN(LTRIM(RTRIM(Descripcion))) > 0)
);

CREATE TABLE ListaArancel (
    IdLista      INT IDENTITY(1,1) NOT NULL PRIMARY KEY,
    IdObraSocial INT NOT NULL CONSTRAINT FK_ListaArancel_ObraSocial REFERENCES ObraSocial (IdObraSocial),
    Nombre       NVARCHAR(100) NOT NULL,       -- como la llama la obra social ("Lista 1600")
    VigenteDesde DATE NOT NULL,
    IdUsuario    INT NOT NULL CONSTRAINT DF_ListaArancel_Usuario DEFAULT CAST(SESSION_CONTEXT(N'IdUsuario') AS INT)
                 CONSTRAINT FK_ListaArancel_Usuario REFERENCES Usuario (IdUsuario),
    FechaCarga   DATETIME2 NOT NULL CONSTRAINT DF_ListaArancel_FechaCarga DEFAULT SYSDATETIME(),
    -- Dos listas que empiezan el mismo día harían ambiguo qué valor rige.
    CONSTRAINT UQ_ListaArancel_Vigencia UNIQUE (IdObraSocial, VigenteDesde),
    CONSTRAINT UQ_ListaArancel_Obra UNIQUE (IdLista, IdObraSocial),
    CONSTRAINT CK_ListaArancel_Nombre CHECK (LEN(LTRIM(RTRIM(Nombre))) > 0)
);

CREATE TABLE Arancel (
    IdLista      INT NOT NULL,
    IdPrestacion INT NOT NULL,
    IdPlan       INT NOT NULL,
    IdObraSocial INT NOT NULL,
    Importe      DECIMAL(12, 2) NOT NULL,
    CONSTRAINT PK_Arancel PRIMARY KEY (IdLista, IdPrestacion, IdPlan),
    -- Lista, práctica y plan tienen que ser de la misma obra social.
    CONSTRAINT FK_Arancel_Lista FOREIGN KEY (IdLista, IdObraSocial) REFERENCES ListaArancel (IdLista, IdObraSocial) ON DELETE CASCADE,
    CONSTRAINT FK_Arancel_Prestacion FOREIGN KEY (IdPrestacion, IdObraSocial) REFERENCES Prestacion (IdPrestacion, IdObraSocial),
    CONSTRAINT FK_Arancel_Plan FOREIGN KEY (IdPlan, IdObraSocial) REFERENCES PlanObraSocial (IdPlan, IdObraSocial),
    CONSTRAINT CK_Arancel_Importe CHECK (Importe >= 0)
);
GO

CREATE INDEX IX_Arancel_Prestacion ON Arancel (IdPrestacion, IdPlan);
GO

------------------------------------------------------------------
-- Las obras sociales con las que trabaja el consultorio y los planes que se
-- conocen (los de OSDE y Swiss Medical se agregan desde la aplicación).
------------------------------------------------------------------
INSERT INTO ObraSocial (Nombre) VALUES (N'OSDE'), (N'Swiss Medical'), (N'Galeno'), (N'Medifé');

INSERT INTO PlanObraSocial (IdObraSocial, Nombre, EdadMinima, EdadMaxima)
SELECT o.IdObraSocial, p.Nombre, p.EdadMinima, p.EdadMaxima
FROM (VALUES
    (N'Galeno', N'Azul',          NULL, NULL),
    (N'Galeno', N'Blanco',        NULL, NULL),
    (N'Galeno', N'Oro',           NULL, NULL),
    (N'Galeno', N'Plata',         NULL, NULL),
    (N'Galeno', N'Azul 200',      NULL, NULL),
    (N'Galeno', N'Plata 250',     NULL, NULL),
    (N'Medifé', N'Bronce 270',    8,    18),
    (N'Medifé', N'Plata 460',     8,    18),
    (N'Medifé', N'Oro',           8,    18),
    (N'Medifé', N'Platinum',      8,    25),
    (N'Medifé', N'Plata Renault', 8,    18)
) p (Obra, Nombre, EdadMinima, EdadMaxima)
JOIN ObraSocial o ON o.Nombre = p.Obra;
GO

------------------------------------------------------------------
-- Paciente: del texto libre a la obra social y el plan elegidos de la lista
------------------------------------------------------------------
ALTER TABLE Paciente ADD IdObraSocial INT NULL, IdPlan INT NULL;
GO

-- Las obras sociales escritas a mano que no estaban en la lista se agregan tal cual
-- (sin distinguir mayúsculas ni tildes: "medife" es Medifé).
INSERT INTO ObraSocial (Nombre)
SELECT MIN(LTRIM(RTRIM(p.ObraSocial)))
FROM Paciente p
WHERE LEN(LTRIM(RTRIM(ISNULL(p.ObraSocial, '')))) > 0
  AND NOT EXISTS (SELECT 1 FROM ObraSocial o
                  WHERE o.Nombre COLLATE Modern_Spanish_CI_AI = LTRIM(RTRIM(p.ObraSocial)) COLLATE Modern_Spanish_CI_AI)
GROUP BY LTRIM(RTRIM(p.ObraSocial)) COLLATE Modern_Spanish_CI_AI;

UPDATE p SET IdObraSocial = o.IdObraSocial
FROM Paciente p
JOIN ObraSocial o ON o.Nombre COLLATE Modern_Spanish_CI_AI = LTRIM(RTRIM(p.ObraSocial)) COLLATE Modern_Spanish_CI_AI;

-- Lo mismo con los planes, dentro de la obra social de cada paciente.
INSERT INTO PlanObraSocial (IdObraSocial, Nombre)
SELECT p.IdObraSocial, MIN(LTRIM(RTRIM(p.PlanCobertura)))
FROM Paciente p
WHERE p.IdObraSocial IS NOT NULL
  AND LEN(LTRIM(RTRIM(ISNULL(p.PlanCobertura, '')))) > 0
  AND NOT EXISTS (SELECT 1 FROM PlanObraSocial pl
                  WHERE pl.IdObraSocial = p.IdObraSocial
                    AND pl.Nombre COLLATE Modern_Spanish_CI_AI = LTRIM(RTRIM(p.PlanCobertura)) COLLATE Modern_Spanish_CI_AI)
GROUP BY p.IdObraSocial, LTRIM(RTRIM(p.PlanCobertura)) COLLATE Modern_Spanish_CI_AI;

UPDATE p SET IdPlan = pl.IdPlan
FROM Paciente p
JOIN PlanObraSocial pl ON pl.IdObraSocial = p.IdObraSocial
 AND pl.Nombre COLLATE Modern_Spanish_CI_AI = LTRIM(RTRIM(p.PlanCobertura)) COLLATE Modern_Spanish_CI_AI;
GO

ALTER TABLE Paciente DROP COLUMN ObraSocial, PlanCobertura;
GO

ALTER TABLE Paciente ADD
    CONSTRAINT FK_Paciente_ObraSocial FOREIGN KEY (IdObraSocial) REFERENCES ObraSocial (IdObraSocial),
    -- El plan tiene que ser de la obra social del paciente.
    CONSTRAINT FK_Paciente_Plan FOREIGN KEY (IdPlan, IdObraSocial) REFERENCES PlanObraSocial (IdPlan, IdObraSocial),
    -- Sin obra social (particular) no hay plan.
    CONSTRAINT CK_Paciente_PlanConObra CHECK (IdPlan IS NULL OR IdObraSocial IS NOT NULL);
GO

CREATE INDEX IX_Paciente_ObraSocial ON Paciente (IdObraSocial, IdPlan);
GO

------------------------------------------------------------------
-- Permisos: una lista cargada por error se borra entera (con sus valores).
-- Obras sociales, planes y prácticas no se borran: se desactivan.
------------------------------------------------------------------
GRANT DELETE ON ListaArancel TO rol_aplicacion;
GRANT DELETE ON Arancel      TO rol_aplicacion;
GO

COMMIT;
GO
