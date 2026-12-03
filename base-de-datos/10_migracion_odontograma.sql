/*
  Migración 10: odontograma
  -------------------------
  Según la ficha en papel y las respuestas de la odontóloga:
    - Numeración internacional (FDI): 32 piezas permanentes (11-18, 21-28,
      31-38, 41-48) y 20 temporales (51-55, 61-65, 71-75, 81-85).
    - Cada pieza tiene 5 caras: oclusal (o incisal), vestibular,
      lingual (o palatina), mesial y distal.
    - Referencias: Caries, Extracción, Limpieza, Endodoncia, Otro.
    - Rojo = a realizar, azul = realizado.
    - Hay UN odontograma por paciente, que se va actualizando.
    - La limpieza es para toda la boca, no por pieza.
    - Datos generales: ortodoncia, implantes, perno, corona, acrílico,
      flexible, cromo.

  Diseño:
    PiezaDental         catálogo fijo de las 52 piezas (dato de referencia).
    OdontogramaMarca    cada marca de la ficha. El odontograma actual son las
                        marcas activas. Pasar de rojo a azul es actualizar la
                        marca (Estado = 'Realizado', con fecha y usuario).
                        Una marca cargada por error no se borra: se da de baja,
                        así queda la historia de cómo fue cambiando.
    OdontogramaGeneral  los datos generales, una fila por paciente.
    vw_OdontogramaActual  marcas activas con su color, para dibujar la ficha.

  Además: Foto.Origen. La odontóloga también recibe estudios por mail y los
  carga ella. Se guarda cómo llegó cada estudio ('Presencial' o 'Mail'); quién
  lo cargó ya estaba en Foto.IdUsuario.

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
-- Catálogo de piezas
------------------------------------------------------------------
CREATE TABLE PiezaDental (
    NumeroPieza TINYINT NOT NULL CONSTRAINT PK_PiezaDental PRIMARY KEY,
    Denticion   VARCHAR(10) NOT NULL
        CONSTRAINT CK_PiezaDental_Denticion CHECK (Denticion IN ('Permanente', 'Temporal')),
    Cuadrante   TINYINT NOT NULL,   -- primer dígito: 1-4 permanentes, 5-8 temporales
    CONSTRAINT CK_PiezaDental_Numero CHECK (
        NumeroPieza / 10 = Cuadrante
        AND (   (Cuadrante BETWEEN 1 AND 4 AND NumeroPieza % 10 BETWEEN 1 AND 8 AND Denticion = 'Permanente')
             OR (Cuadrante BETWEEN 5 AND 8 AND NumeroPieza % 10 BETWEEN 1 AND 5 AND Denticion = 'Temporal'))
    )
);
GO

-- Las 52 piezas: cuadrantes 1-4 con 8 piezas, cuadrantes 5-8 con 5.
INSERT INTO PiezaDental (NumeroPieza, Denticion, Cuadrante)
SELECT c.Cuadrante * 10 + p.Pieza,
       IIF(c.Cuadrante <= 4, 'Permanente', 'Temporal'),
       c.Cuadrante
FROM (VALUES (1), (2), (3), (4), (5), (6), (7), (8)) c (Cuadrante)
CROSS JOIN (VALUES (1), (2), (3), (4), (5), (6), (7), (8)) p (Pieza)
WHERE p.Pieza <= IIF(c.Cuadrante <= 4, 8, 5);
GO

------------------------------------------------------------------
-- Marcas del odontograma
------------------------------------------------------------------
CREATE TABLE OdontogramaMarca (
    IdMarca            INT IDENTITY(1,1) NOT NULL CONSTRAINT PK_OdontogramaMarca PRIMARY KEY,
    IdPaciente         INT NOT NULL CONSTRAINT FK_Marca_Paciente REFERENCES Paciente (IdPaciente),
    NumeroPieza        TINYINT NULL CONSTRAINT FK_Marca_Pieza REFERENCES PiezaDental (NumeroPieza),
    Cara               VARCHAR(10) NULL
        CONSTRAINT CK_Marca_Cara CHECK (Cara IN ('Oclusal', 'Vestibular', 'Lingual', 'Mesial', 'Distal')),
    Tipo               VARCHAR(12) NOT NULL
        CONSTRAINT CK_Marca_Tipo CHECK (Tipo IN ('Caries', 'Extraccion', 'Limpieza', 'Endodoncia', 'Otro')),
    Detalle            NVARCHAR(300) NULL,
    Estado             VARCHAR(10) NOT NULL CONSTRAINT DF_Marca_Estado DEFAULT 'ARealizar'
        CONSTRAINT CK_Marca_Estado CHECK (Estado IN ('ARealizar', 'Realizado')),
    IdConsulta         INT NULL,          -- consulta en la que se detectó, si corresponde
    FechaRegistro      DATETIME2 NOT NULL CONSTRAINT DF_Marca_FechaRegistro DEFAULT SYSDATETIME(),
    IdUsuario          INT NOT NULL CONSTRAINT FK_Marca_Usuario REFERENCES Usuario (IdUsuario),
    FechaRealizado     DATETIME2 NULL,
    IdUsuarioRealizado INT NULL CONSTRAINT FK_Marca_UsuarioRealizado REFERENCES Usuario (IdUsuario),
    FechaBaja          DATETIME2 NULL,    -- marca cargada por error
    IdUsuarioBaja      INT NULL CONSTRAINT FK_Marca_UsuarioBaja REFERENCES Usuario (IdUsuario),

    -- La consulta tiene que ser del mismo paciente (como en la migración 06).
    CONSTRAINT FK_Marca_ConsultaMismoPaciente
        FOREIGN KEY (IdConsulta, IdPaciente) REFERENCES Consulta (IdConsulta, IdPaciente),

    -- La limpieza es para toda la boca; todo lo demás va en una pieza.
    CONSTRAINT CK_Marca_Pieza CHECK (
        (Tipo = 'Limpieza' AND NumeroPieza IS NULL AND Cara IS NULL)
        OR (Tipo <> 'Limpieza' AND NumeroPieza IS NOT NULL)
    ),
    -- Extracción y endodoncia son de la pieza entera; caries y "otro" pueden ir en una cara.
    CONSTRAINT CK_Marca_CaraSegunTipo CHECK (Cara IS NULL OR Tipo IN ('Caries', 'Otro')),
    -- "Otro" tiene que decir qué es.
    CONSTRAINT CK_Marca_DetalleOtro CHECK (Tipo <> 'Otro' OR NULLIF(LTRIM(RTRIM(Detalle)), N'') IS NOT NULL),
    -- Azul = realizado, siempre con fecha y quién lo hizo. Rojo = sin esos datos.
    CONSTRAINT CK_Marca_Realizado CHECK (
        (Estado = 'ARealizar' AND FechaRealizado IS NULL AND IdUsuarioRealizado IS NULL)
        OR (Estado = 'Realizado' AND FechaRealizado IS NOT NULL AND IdUsuarioRealizado IS NOT NULL)
    ),
    CONSTRAINT CK_Marca_Baja CHECK (
        (FechaBaja IS NULL AND IdUsuarioBaja IS NULL)
        OR (FechaBaja IS NOT NULL AND IdUsuarioBaja IS NOT NULL)
    )
);
GO

-- No puede haber dos marcas pendientes iguales (misma pieza, cara y tipo).
-- Una vez realizada, la misma marca puede volver a aparecer (por ejemplo, una caries nueva).
CREATE UNIQUE INDEX UX_Marca_PendienteUnica
    ON OdontogramaMarca (IdPaciente, NumeroPieza, Cara, Tipo)
    WHERE FechaBaja IS NULL AND Estado = 'ARealizar';

CREATE INDEX IX_Marca_Paciente ON OdontogramaMarca (IdPaciente) WHERE FechaBaja IS NULL;
GO

------------------------------------------------------------------
-- Datos generales (una fila por paciente: un único odontograma)
------------------------------------------------------------------
CREATE TABLE OdontogramaGeneral (
    IdPaciente             INT NOT NULL CONSTRAINT PK_OdontogramaGeneral PRIMARY KEY
                               CONSTRAINT FK_OdontogramaGeneral_Paciente REFERENCES Paciente (IdPaciente),
    Ortodoncia             NVARCHAR(300) NULL,
    Implantes              NVARCHAR(300) NULL,
    Perno                  NVARCHAR(300) NULL,
    Corona                 NVARCHAR(300) NULL,
    Acrilico               NVARCHAR(300) NULL,
    Flexible               NVARCHAR(300) NULL,
    Cromo                  NVARCHAR(300) NULL,
    FechaActualizacion     DATETIME2 NOT NULL CONSTRAINT DF_OdontogramaGeneral_Fecha DEFAULT SYSDATETIME(),
    IdUsuarioActualizacion INT NOT NULL CONSTRAINT FK_OdontogramaGeneral_Usuario REFERENCES Usuario (IdUsuario)
);
GO

------------------------------------------------------------------
-- Odontograma actual, con el color de cada marca
------------------------------------------------------------------
CREATE VIEW vw_OdontogramaActual
AS
SELECT
    m.IdMarca,
    m.IdPaciente,
    m.NumeroPieza,
    pd.Denticion,
    m.Cara,
    m.Tipo,
    m.Detalle,
    m.Estado,
    CASE m.Estado WHEN 'ARealizar' THEN 'Rojo' ELSE 'Azul' END AS Color,
    m.FechaRegistro,
    m.FechaRealizado
FROM OdontogramaMarca m
LEFT JOIN PiezaDental pd ON pd.NumeroPieza = m.NumeroPieza   -- la limpieza no tiene pieza
WHERE m.FechaBaja IS NULL;
GO

------------------------------------------------------------------
-- Estudios recibidos por mail
------------------------------------------------------------------
ALTER TABLE Foto ADD Origen VARCHAR(12) NOT NULL
    CONSTRAINT DF_Foto_Origen DEFAULT 'Presencial'
    CONSTRAINT CK_Foto_Origen CHECK (Origen IN ('Presencial', 'Mail'));
GO

COMMIT TRANSACTION;
GO
