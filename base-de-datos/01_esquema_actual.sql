-- Esquema actual de SistemaOdontologico, exportado desde .\SQLEXPRESS el 2026-12-03 21:10.
-- Generado automaticamente a partir de la base real (solo estructura, sin datos).
-- Incluye las migraciones 02 a 15.
-- No ejecutar sobre la base existente: crea todo desde cero.

CREATE DATABASE SistemaOdontologico;
GO
USE SistemaOdontologico;
GO

SET ANSI_NULLS ON
GO

SET QUOTED_IDENTIFIER ON
GO

CREATE TABLE [dbo].[Cargo](
	[IdCargo] [int] IDENTITY(1,1) NOT NULL,
	[IdPaciente] [int] NOT NULL,
	[IdConsulta] [int] NULL,
	[IdTarifa] [int] NULL,
	[IdUsuarioCreador] [int] NOT NULL,
	[Descripcion] [nvarchar](250) NOT NULL,
	[Importe] [decimal](12, 2) NOT NULL,
	[FechaCargo] [datetime2](7) NOT NULL,
	[Estado] [varchar](20) NOT NULL,
	[MotivoAnulacion] [nvarchar](500) NULL,
PRIMARY KEY CLUSTERED 
(
	[IdCargo] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, IGNORE_DUP_KEY = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
) ON [PRIMARY]
GO

SET ANSI_NULLS ON
GO

SET QUOTED_IDENTIFIER ON
GO

CREATE TABLE [dbo].[PagoCargo](
	[IdPagoCargo] [int] IDENTITY(1,1) NOT NULL,
	[IdPago] [int] NOT NULL,
	[IdCargo] [int] NOT NULL,
	[ImporteAplicado] [decimal](12, 2) NOT NULL,
PRIMARY KEY CLUSTERED 
(
	[IdPagoCargo] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, IGNORE_DUP_KEY = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY],
 CONSTRAINT [UQ_PagoCargo] UNIQUE NONCLUSTERED 
(
	[IdPago] ASC,
	[IdCargo] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, IGNORE_DUP_KEY = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
) ON [PRIMARY]
GO

SET ANSI_NULLS ON
GO

SET QUOTED_IDENTIFIER ON
GO


------------------------------------------------------------------
-- Saldo de cada cargo activo
------------------------------------------------------------------
CREATE VIEW vw_SaldoCargo
AS
SELECT
    c.IdCargo,
    c.IdPaciente,
    c.IdConsulta,
    c.Descripcion,
    c.FechaCargo,
    c.Importe,
    ISNULL(a.TotalPagado, 0)             AS TotalPagado,
    c.Importe - ISNULL(a.TotalPagado, 0) AS Saldo,
    DATEDIFF(DAY, CAST(c.FechaCargo AS DATE), CAST(SYSDATETIME() AS DATE)) AS DiasDesdeCargo
FROM Cargo c
LEFT JOIN (
    SELECT IdCargo, SUM(ImporteAplicado) AS TotalPagado
    FROM PagoCargo
    GROUP BY IdCargo
) a ON a.IdCargo = c.IdCargo
WHERE c.Estado = 'Activo';
GO

SET ANSI_NULLS ON
GO

SET QUOTED_IDENTIFIER ON
GO

CREATE TABLE [dbo].[Pago](
	[IdPago] [int] IDENTITY(1,1) NOT NULL,
	[IdPaciente] [int] NOT NULL,
	[IdUsuario] [int] NOT NULL,
	[FechaHoraPago] [datetime2](7) NOT NULL,
	[Importe] [decimal](12, 2) NOT NULL,
	[MetodoPago] [varchar](20) NOT NULL,
	[Observaciones] [nvarchar](500) NULL,
	[NumeroFactura] [varchar](20) NULL,
	[FechaFactura] [date] NULL,
	[RutaFactura] [varchar](500) NULL,
	[Estado] [varchar](20) NOT NULL,
	[MotivoAnulacion] [nvarchar](500) NULL,
PRIMARY KEY CLUSTERED 
(
	[IdPago] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, IGNORE_DUP_KEY = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY],
 CONSTRAINT [UQ_Pago_Paciente] UNIQUE NONCLUSTERED 
(
	[IdPago] ASC,
	[IdPaciente] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, IGNORE_DUP_KEY = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
) ON [PRIMARY]
GO

SET ANSI_NULLS ON
GO

SET QUOTED_IDENTIFIER ON
GO

CREATE TABLE [dbo].[ContactoDeuda](
	[IdContacto] [int] IDENTITY(1,1) NOT NULL,
	[IdPaciente] [int] NOT NULL,
	[IdUsuario] [int] NOT NULL,
	[FechaHora] [datetime2](7) NOT NULL,
	[MedioContacto] [varchar](20) NOT NULL,
	[Resultado] [nvarchar](150) NULL,
	[Observaciones] [nvarchar](500) NULL,
PRIMARY KEY CLUSTERED 
(
	[IdContacto] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, IGNORE_DUP_KEY = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
) ON [PRIMARY]
GO

SET ANSI_NULLS ON
GO

SET QUOTED_IDENTIFIER ON
GO

CREATE TABLE [dbo].[Paciente](
	[IdPaciente] [int] IDENTITY(1,1) NOT NULL,
	[Nombre] [varchar](100) NOT NULL,
	[Apellido] [varchar](100) NOT NULL,
	[DNI] [varchar](20) NOT NULL,
	[FechaNacimiento] [date] NULL,
	[Direccion] [varchar](200) NULL,
	[Localidad] [varchar](100) NULL,
	[CodigoPostal] [varchar](15) NULL,
	[Email] [varchar](150) NULL,
	[Telefono] [varchar](30) NULL,
	[NumeroAfiliado] [varchar](50) NULL,
	[TelefonoLaboral] [varchar](30) NULL,
	[Empresa] [varchar](100) NULL,
	[IdObraSocial] [int] NULL,
	[IdPlan] [int] NULL,
PRIMARY KEY CLUSTERED 
(
	[IdPaciente] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, IGNORE_DUP_KEY = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY],
UNIQUE NONCLUSTERED 
(
	[DNI] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, IGNORE_DUP_KEY = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
) ON [PRIMARY]
GO

SET ANSI_NULLS ON
GO

SET QUOTED_IDENTIFIER ON
GO

CREATE VIEW vw_DeudaPaciente
AS
WITH Deuda AS (
    SELECT
        IdPaciente,
        COUNT(*)            AS CargosImpagos,
        SUM(Saldo)          AS DeudaTotal,
        MIN(FechaCargo)     AS FechaCargoMasAntiguo,
        MAX(DiasDesdeCargo) AS DiasDeudaMasAntigua
    FROM vw_SaldoCargo
    WHERE Saldo > 0
    GROUP BY IdPaciente
),
SaldoAFavor AS (
    -- Plata que el paciente pagó y todavía no se aplicó a ningún cargo.
    SELECT
        p.IdPaciente,
        SUM(p.Importe - ISNULL(a.TotalAplicado, 0)) AS SaldoAFavor
    FROM Pago p
    LEFT JOIN (
        SELECT IdPago, SUM(ImporteAplicado) AS TotalAplicado
        FROM PagoCargo
        GROUP BY IdPago
    ) a ON a.IdPago = p.IdPago
    WHERE p.Estado = 'Activo'
    GROUP BY p.IdPaciente
),
UltimoContacto AS (
    SELECT IdPaciente, MAX(FechaHora) AS FechaUltimoContacto
    FROM ContactoDeuda
    GROUP BY IdPaciente
)
SELECT
    d.IdPaciente,
    pa.Apellido,
    pa.Nombre,
    pa.Telefono,
    pa.Email,
    d.CargosImpagos,
    d.DeudaTotal,
    ISNULL(f.SaldoAFavor, 0) AS SaldoAFavor,
    d.FechaCargoMasAntiguo,
    d.DiasDeudaMasAntigua,
    u.FechaUltimoContacto
FROM Deuda d
INNER JOIN Paciente pa ON pa.IdPaciente = d.IdPaciente
LEFT JOIN SaldoAFavor f ON f.IdPaciente = d.IdPaciente
LEFT JOIN UltimoContacto u ON u.IdPaciente = d.IdPaciente;
GO

SET ANSI_NULLS ON
GO

SET QUOTED_IDENTIFIER ON
GO


------------------------------------------------------------------
-- Alerta: deudas con más de 3 días
------------------------------------------------------------------
CREATE VIEW vw_AlertaDeuda
AS
SELECT
    d.IdPaciente,
    d.Apellido,
    d.Nombre,
    d.Telefono,
    d.Email,
    d.CargosImpagos,
    d.DeudaTotal,
    d.SaldoAFavor,
    d.FechaCargoMasAntiguo,
    d.DiasDeudaMasAntigua,
    d.FechaUltimoContacto,
    -- Parte de la deuda que ya pasó los 3 días (puede haber cargos más nuevos).
    (
        SELECT SUM(s.Saldo)
        FROM vw_SaldoCargo s
        WHERE s.IdPaciente = d.IdPaciente
          AND s.Saldo > 0
          AND s.DiasDesdeCargo > 3
    ) AS DeudaVencida
FROM vw_DeudaPaciente d
WHERE d.DiasDeudaMasAntigua > 3;
GO

SET ANSI_NULLS ON
GO

SET QUOTED_IDENTIFIER ON
GO

CREATE TABLE [dbo].[Tarifa](
	[IdTarifa] [int] IDENTITY(1,1) NOT NULL,
	[IdUsuario] [int] NOT NULL,
	[Nombre] [nvarchar](150) NOT NULL,
	[Importe] [decimal](12, 2) NOT NULL,
	[FechaVigenciaDesde] [date] NOT NULL,
	[FechaVigenciaHasta] [date] NULL,
	[Activa] [bit] NOT NULL,
PRIMARY KEY CLUSTERED 
(
	[IdTarifa] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, IGNORE_DUP_KEY = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
) ON [PRIMARY]
GO

SET ANSI_NULLS ON
GO

SET QUOTED_IDENTIFIER ON
GO

CREATE TABLE [dbo].[ConsultaAclaracion](
	[IdAclaracion] [int] IDENTITY(1,1) NOT NULL,
	[IdConsulta] [int] NOT NULL,
	[IdUsuario] [int] NOT NULL,
	[FechaHora] [datetime2](7) NOT NULL,
	[Texto] [nvarchar](1000) NOT NULL,
PRIMARY KEY CLUSTERED 
(
	[IdAclaracion] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, IGNORE_DUP_KEY = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
) ON [PRIMARY]
GO

SET ANSI_NULLS ON
GO

SET QUOTED_IDENTIFIER ON
GO

CREATE TABLE [dbo].[Auditoria](
	[IdAuditoria] [int] IDENTITY(1,1) NOT NULL,
	[IdUsuario] [int] NOT NULL,
	[FechaHora] [datetime2](7) NOT NULL,
	[TipoOperacion] [varchar](30) NOT NULL,
	[Entidad] [varchar](100) NOT NULL,
	[IdRegistro] [int] NOT NULL,
	[ValorAnterior] [nvarchar](max) NULL,
	[ValorNuevo] [nvarchar](max) NULL,
	[Motivo] [nvarchar](500) NULL,
PRIMARY KEY CLUSTERED 
(
	[IdAuditoria] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, IGNORE_DUP_KEY = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
) ON [PRIMARY] TEXTIMAGE_ON [PRIMARY]
GO

SET ANSI_NULLS ON
GO

SET QUOTED_IDENTIFIER ON
GO

CREATE TABLE [dbo].[HistorialTurno](
	[IdHistorialTurno] [int] IDENTITY(1,1) NOT NULL,
	[IdTurno] [int] NOT NULL,
	[IdUsuario] [int] NOT NULL,
	[FechaHoraCambio] [datetime2](7) NOT NULL,
	[TipoCambio] [varchar](50) NOT NULL,
	[EstadoAnterior] [varchar](20) NULL,
	[EstadoNuevo] [varchar](20) NULL,
	[FechaHoraInicioAnterior] [datetime2](7) NULL,
	[FechaHoraFinAnterior] [datetime2](7) NULL,
	[FechaHoraInicioNueva] [datetime2](7) NULL,
	[FechaHoraFinNueva] [datetime2](7) NULL,
	[Observaciones] [nvarchar](500) NULL,
PRIMARY KEY CLUSTERED 
(
	[IdHistorialTurno] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, IGNORE_DUP_KEY = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
) ON [PRIMARY]
GO

SET ANSI_NULLS ON
GO

SET QUOTED_IDENTIFIER ON
GO

CREATE TABLE [dbo].[FirmaConsulta](
	[IdFirma] [int] IDENTITY(1,1) NOT NULL,
	[IdConsulta] [int] NOT NULL,
	[IdUsuario] [int] NOT NULL,
	[FechaHoraFirma] [datetime2](7) NOT NULL,
	[Aclaracion] [nvarchar](200) NULL,
	[DNIConfirmacion] [varchar](20) NOT NULL,
	[RutaFirma] [varchar](500) NOT NULL,
PRIMARY KEY CLUSTERED 
(
	[IdFirma] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, IGNORE_DUP_KEY = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY],
 CONSTRAINT [UQ_FirmaConsulta_Consulta] UNIQUE NONCLUSTERED 
(
	[IdConsulta] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, IGNORE_DUP_KEY = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
) ON [PRIMARY]
GO

SET ANSI_NULLS ON
GO

SET QUOTED_IDENTIFIER ON
GO

CREATE TABLE [dbo].[Notificacion](
	[IdNotificacion] [int] IDENTITY(1,1) NOT NULL,
	[IdConsulta] [int] NULL,
	[IdUsuarioDestino] [int] NULL,
	[FechaCreacion] [datetime2](7) NOT NULL,
	[Tipo] [varchar](50) NOT NULL,
	[Mensaje] [nvarchar](500) NOT NULL,
	[Estado] [varchar](20) NOT NULL,
	[FechaRevision] [datetime2](7) NULL,
	[IdTurno] [int] NULL,
	[RolDestino] [varchar](30) NULL,
PRIMARY KEY CLUSTERED 
(
	[IdNotificacion] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, IGNORE_DUP_KEY = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
) ON [PRIMARY]
GO

SET ANSI_NULLS ON
GO

SET QUOTED_IDENTIFIER ON
GO

CREATE TABLE [dbo].[PiezaDental](
	[NumeroPieza] [tinyint] NOT NULL,
	[Denticion] [varchar](10) NOT NULL,
	[Cuadrante] [tinyint] NOT NULL,
 CONSTRAINT [PK_PiezaDental] PRIMARY KEY CLUSTERED 
(
	[NumeroPieza] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, IGNORE_DUP_KEY = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
) ON [PRIMARY]
GO

SET ANSI_NULLS ON
GO

SET QUOTED_IDENTIFIER ON
GO

CREATE TABLE [dbo].[VersionFormularioMedico](
	[IdVersionFormulario] [int] IDENTITY(1,1) NOT NULL,
	[NumeroVersion] [int] NOT NULL,
	[FechaCreacion] [datetime2](7) NOT NULL,
	[RutaArchivo] [varchar](500) NOT NULL,
	[Estado] [varchar](20) NOT NULL,
	[Definicion] [nvarchar](max) NULL,
PRIMARY KEY CLUSTERED 
(
	[IdVersionFormulario] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, IGNORE_DUP_KEY = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY],
UNIQUE NONCLUSTERED 
(
	[NumeroVersion] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, IGNORE_DUP_KEY = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
) ON [PRIMARY] TEXTIMAGE_ON [PRIMARY]
GO

SET ANSI_NULLS ON
GO

SET QUOTED_IDENTIFIER ON
GO

CREATE TABLE [dbo].[ListaArancel](
	[IdLista] [int] IDENTITY(1,1) NOT NULL,
	[IdObraSocial] [int] NOT NULL,
	[Nombre] [nvarchar](100) NOT NULL,
	[VigenteDesde] [date] NOT NULL,
	[IdUsuario] [int] NOT NULL,
	[FechaCarga] [datetime2](7) NOT NULL,
PRIMARY KEY CLUSTERED 
(
	[IdLista] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, IGNORE_DUP_KEY = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY],
 CONSTRAINT [UQ_ListaArancel_Obra] UNIQUE NONCLUSTERED 
(
	[IdLista] ASC,
	[IdObraSocial] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, IGNORE_DUP_KEY = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY],
 CONSTRAINT [UQ_ListaArancel_Vigencia] UNIQUE NONCLUSTERED 
(
	[IdObraSocial] ASC,
	[VigenteDesde] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, IGNORE_DUP_KEY = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
) ON [PRIMARY]
GO

SET ANSI_NULLS ON
GO

SET QUOTED_IDENTIFIER ON
GO

CREATE TABLE [dbo].[ObraSocial](
	[IdObraSocial] [int] IDENTITY(1,1) NOT NULL,
	[Nombre] [nvarchar](100) NOT NULL,
	[Activa] [bit] NOT NULL,
PRIMARY KEY CLUSTERED 
(
	[IdObraSocial] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, IGNORE_DUP_KEY = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY],
 CONSTRAINT [UQ_ObraSocial_Nombre] UNIQUE NONCLUSTERED 
(
	[Nombre] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, IGNORE_DUP_KEY = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
) ON [PRIMARY]
GO

SET ANSI_NULLS ON
GO

SET QUOTED_IDENTIFIER ON
GO

CREATE TABLE [dbo].[Usuario](
	[IdUsuario] [int] IDENTITY(1,1) NOT NULL,
	[Nombre] [varchar](100) NOT NULL,
	[Email] [varchar](150) NOT NULL,
	[ContrasenaHash] [varchar](255) NOT NULL,
	[Rol] [varchar](30) NOT NULL,
	[Activo] [bit] NOT NULL,
	[IntentosFallidos] [int] NOT NULL,
	[BloqueadoHasta] [datetime2](0) NULL,
	[SelloSeguridad] [uniqueidentifier] NOT NULL,
PRIMARY KEY CLUSTERED 
(
	[IdUsuario] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, IGNORE_DUP_KEY = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY],
UNIQUE NONCLUSTERED 
(
	[Email] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, IGNORE_DUP_KEY = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
) ON [PRIMARY]
GO

SET ANSI_NULLS ON
GO

SET QUOTED_IDENTIFIER ON
GO

CREATE TABLE [dbo].[Procedimiento](
	[IdProcedimiento] [int] IDENTITY(1,1) NOT NULL,
	[IdConsulta] [int] NOT NULL,
	[Descripcion] [nvarchar](300) NOT NULL,
	[Observaciones] [nvarchar](max) NULL,
PRIMARY KEY CLUSTERED 
(
	[IdProcedimiento] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, IGNORE_DUP_KEY = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
) ON [PRIMARY] TEXTIMAGE_ON [PRIMARY]
GO

SET ANSI_NULLS ON
GO

SET QUOTED_IDENTIFIER ON
GO

CREATE TABLE [dbo].[Disponibilidad](
	[IdDisponibilidad] [int] IDENTITY(1,1) NOT NULL,
	[IdOdontologa] [int] NOT NULL,
	[IdUsuarioCreador] [int] NOT NULL,
	[FechaHoraInicio] [datetime2](7) NOT NULL,
	[FechaHoraFin] [datetime2](7) NOT NULL,
	[Estado] [varchar](20) NOT NULL,
PRIMARY KEY CLUSTERED 
(
	[IdDisponibilidad] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, IGNORE_DUP_KEY = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
) ON [PRIMARY]
GO

SET ANSI_NULLS ON
GO

SET QUOTED_IDENTIFIER ON
GO

CREATE TABLE [dbo].[Prestacion](
	[IdPrestacion] [int] IDENTITY(1,1) NOT NULL,
	[IdObraSocial] [int] NOT NULL,
	[Codigo] [varchar](20) NOT NULL,
	[Descripcion] [nvarchar](200) NOT NULL,
	[Activa] [bit] NOT NULL,
PRIMARY KEY CLUSTERED 
(
	[IdPrestacion] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, IGNORE_DUP_KEY = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY],
 CONSTRAINT [UQ_Prestacion_Codigo] UNIQUE NONCLUSTERED 
(
	[IdObraSocial] ASC,
	[Codigo] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, IGNORE_DUP_KEY = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY],
 CONSTRAINT [UQ_Prestacion_Obra] UNIQUE NONCLUSTERED 
(
	[IdPrestacion] ASC,
	[IdObraSocial] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, IGNORE_DUP_KEY = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
) ON [PRIMARY]
GO

SET ANSI_NULLS ON
GO

SET QUOTED_IDENTIFIER ON
GO

CREATE TABLE [dbo].[Arancel](
	[IdLista] [int] NOT NULL,
	[IdPrestacion] [int] NOT NULL,
	[IdPlan] [int] NOT NULL,
	[IdObraSocial] [int] NOT NULL,
	[Importe] [decimal](12, 2) NOT NULL,
 CONSTRAINT [PK_Arancel] PRIMARY KEY CLUSTERED 
(
	[IdLista] ASC,
	[IdPrestacion] ASC,
	[IdPlan] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, IGNORE_DUP_KEY = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
) ON [PRIMARY]
GO

SET ANSI_NULLS ON
GO

SET QUOTED_IDENTIFIER ON
GO

CREATE TABLE [dbo].[PlanObraSocial](
	[IdPlan] [int] IDENTITY(1,1) NOT NULL,
	[IdObraSocial] [int] NOT NULL,
	[Nombre] [nvarchar](100) NOT NULL,
	[EdadMinima] [tinyint] NULL,
	[EdadMaxima] [tinyint] NULL,
	[Activo] [bit] NOT NULL,
PRIMARY KEY CLUSTERED 
(
	[IdPlan] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, IGNORE_DUP_KEY = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY],
 CONSTRAINT [UQ_PlanObraSocial_Nombre] UNIQUE NONCLUSTERED 
(
	[IdObraSocial] ASC,
	[Nombre] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, IGNORE_DUP_KEY = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY],
 CONSTRAINT [UQ_PlanObraSocial_Obra] UNIQUE NONCLUSTERED 
(
	[IdPlan] ASC,
	[IdObraSocial] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, IGNORE_DUP_KEY = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
) ON [PRIMARY]
GO

SET ANSI_NULLS ON
GO

SET QUOTED_IDENTIFIER ON
GO

CREATE TABLE [dbo].[Turno](
	[IdTurno] [int] IDENTITY(1,1) NOT NULL,
	[IdPaciente] [int] NOT NULL,
	[IdOdontologa] [int] NOT NULL,
	[FechaHoraInicio] [datetime2](7) NOT NULL,
	[FechaHoraFin] [datetime2](7) NOT NULL,
	[EstadoTurno] [varchar](20) NOT NULL,
	[EstadoAsistencia] [varchar](20) NOT NULL,
	[HoraLlegada] [datetime2](7) NULL,
	[IdUsuarioRegistroLlegada] [int] NULL,
	[ConsultaRealizada] [bit] NULL,
	[IdUsuarioConfirmaConsulta] [int] NULL,
	[FechaHoraConfirmacionConsulta] [datetime2](7) NULL,
	[TieneConflictoHorario] [bit] NOT NULL,
	[Observaciones] [nvarchar](500) NULL,
	[MotivoCancelacion] [nvarchar](500) NULL,
	[EsSobreturno] [bit] NOT NULL,
PRIMARY KEY CLUSTERED 
(
	[IdTurno] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, IGNORE_DUP_KEY = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY],
 CONSTRAINT [UQ_Turno_Paciente] UNIQUE NONCLUSTERED 
(
	[IdTurno] ASC,
	[IdPaciente] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, IGNORE_DUP_KEY = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
) ON [PRIMARY]
GO

SET ANSI_NULLS ON
GO

SET QUOTED_IDENTIFIER ON
GO

CREATE TABLE [dbo].[OdontogramaMarca](
	[IdMarca] [int] IDENTITY(1,1) NOT NULL,
	[IdPaciente] [int] NOT NULL,
	[NumeroPieza] [tinyint] NULL,
	[Cara] [varchar](10) NULL,
	[Tipo] [varchar](12) NOT NULL,
	[Detalle] [nvarchar](300) NULL,
	[Estado] [varchar](10) NOT NULL,
	[IdConsulta] [int] NULL,
	[FechaRegistro] [datetime2](7) NOT NULL,
	[IdUsuario] [int] NOT NULL,
	[FechaRealizado] [datetime2](7) NULL,
	[IdUsuarioRealizado] [int] NULL,
	[FechaBaja] [datetime2](7) NULL,
	[IdUsuarioBaja] [int] NULL,
 CONSTRAINT [PK_OdontogramaMarca] PRIMARY KEY CLUSTERED 
(
	[IdMarca] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, IGNORE_DUP_KEY = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
) ON [PRIMARY]
GO

SET ANSI_NULLS ON
GO

SET QUOTED_IDENTIFIER ON
GO

CREATE TABLE [dbo].[OdontogramaGeneral](
	[IdPaciente] [int] NOT NULL,
	[Ortodoncia] [nvarchar](300) NULL,
	[Implantes] [nvarchar](300) NULL,
	[Perno] [nvarchar](300) NULL,
	[Corona] [nvarchar](300) NULL,
	[Acrilico] [nvarchar](300) NULL,
	[Flexible] [nvarchar](300) NULL,
	[Cromo] [nvarchar](300) NULL,
	[FechaActualizacion] [datetime2](7) NOT NULL,
	[IdUsuarioActualizacion] [int] NOT NULL,
 CONSTRAINT [PK_OdontogramaGeneral] PRIMARY KEY CLUSTERED 
(
	[IdPaciente] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, IGNORE_DUP_KEY = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
) ON [PRIMARY]
GO

SET ANSI_NULLS ON
GO

SET QUOTED_IDENTIFIER ON
GO

CREATE TABLE [dbo].[Foto](
	[IdFoto] [int] IDENTITY(1,1) NOT NULL,
	[IdPaciente] [int] NOT NULL,
	[IdConsulta] [int] NULL,
	[IdUsuario] [int] NOT NULL,
	[FechaCarga] [datetime2](7) NOT NULL,
	[Descripcion] [nvarchar](300) NULL,
	[RutaRelativa] [varchar](500) NOT NULL,
	[TipoEstudio] [varchar](30) NOT NULL,
	[FechaEstudio] [date] NULL,
	[Origen] [varchar](12) NOT NULL,
PRIMARY KEY CLUSTERED 
(
	[IdFoto] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, IGNORE_DUP_KEY = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
) ON [PRIMARY]
GO

SET ANSI_NULLS ON
GO

SET QUOTED_IDENTIFIER ON
GO

CREATE TABLE [dbo].[Consulta](
	[IdConsulta] [int] IDENTITY(1,1) NOT NULL,
	[IdPaciente] [int] NOT NULL,
	[FechaHoraConsulta] [datetime2](7) NOT NULL,
	[Motivo] [nvarchar](500) NULL,
	[Observaciones] [nvarchar](max) NULL,
	[EvolucionClinica] [nvarchar](max) NULL,
	[FechaProximoControl] [date] NULL,
	[ObservacionesProximoControl] [nvarchar](500) NULL,
	[IdOdontologa] [int] NOT NULL,
	[IdTurno] [int] NULL,
	[IdUsuarioRegistro] [int] NOT NULL,
	[FechaHoraRegistro] [datetime2](7) NOT NULL,
	[SinCargo] [bit] NOT NULL,
	[MotivoSinCargo] [nvarchar](200) NULL,
PRIMARY KEY CLUSTERED 
(
	[IdConsulta] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, IGNORE_DUP_KEY = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY],
 CONSTRAINT [UQ_Consulta_Paciente] UNIQUE NONCLUSTERED 
(
	[IdConsulta] ASC,
	[IdPaciente] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, IGNORE_DUP_KEY = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
) ON [PRIMARY] TEXTIMAGE_ON [PRIMARY]
GO

SET ANSI_NULLS ON
GO

SET QUOTED_IDENTIFIER ON
GO

CREATE TABLE [dbo].[ComprobantePago](
	[IdComprobante] [int] IDENTITY(1,1) NOT NULL,
	[IdPaciente] [int] NOT NULL,
	[IdPago] [int] NULL,
	[IdUsuarioRevision] [int] NULL,
	[RutaRelativa] [varchar](500) NOT NULL,
	[FechaRecepcion] [datetime2](7) NOT NULL,
	[EstadoRevision] [varchar](20) NOT NULL,
	[FechaRevision] [datetime2](7) NULL,
	[Observaciones] [nvarchar](500) NULL,
PRIMARY KEY CLUSTERED 
(
	[IdComprobante] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, IGNORE_DUP_KEY = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
) ON [PRIMARY]
GO

SET ANSI_NULLS ON
GO

SET QUOTED_IDENTIFIER ON
GO

CREATE TABLE [dbo].[AntecedentePaciente](
	[IdAntecedente] [int] IDENTITY(1,1) NOT NULL,
	[IdPaciente] [int] NOT NULL,
	[Tipo] [varchar](20) NOT NULL,
	[Descripcion] [nvarchar](500) NOT NULL,
	[EsAlerta] [bit] NOT NULL,
	[FechaRegistro] [datetime2](7) NOT NULL,
	[IdUsuario] [int] NOT NULL,
	[FechaBaja] [datetime2](7) NULL,
	[IdUsuarioBaja] [int] NULL,
 CONSTRAINT [PK_AntecedentePaciente] PRIMARY KEY CLUSTERED 
(
	[IdAntecedente] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, IGNORE_DUP_KEY = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
) ON [PRIMARY]
GO

SET ANSI_NULLS ON
GO

SET QUOTED_IDENTIFIER ON
GO

CREATE TABLE [dbo].[CuestionarioMedico](
	[IdCuestionario] [int] IDENTITY(1,1) NOT NULL,
	[IdPaciente] [int] NOT NULL,
	[IdVersionFormulario] [int] NOT NULL,
	[FechaCompletado] [datetime2](7) NOT NULL,
	[Respuestas] [nvarchar](max) NOT NULL,
	[Aclaracion] [nvarchar](500) NULL,
	[DNIConfirmacion] [varchar](20) NOT NULL,
	[FechaFirma] [datetime2](7) NULL,
	[RutaFirma] [varchar](500) NULL,
PRIMARY KEY CLUSTERED 
(
	[IdCuestionario] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, IGNORE_DUP_KEY = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
) ON [PRIMARY] TEXTIMAGE_ON [PRIMARY]
GO

CREATE NONCLUSTERED INDEX [IX_ConsultaAclaracion_Consulta] ON [dbo].[ConsultaAclaracion]
(
	[IdConsulta] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, SORT_IN_TEMPDB = OFF, DROP_EXISTING = OFF, ONLINE = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
GO

CREATE NONCLUSTERED INDEX [IX_Notificacion_Turno] ON [dbo].[Notificacion]
(
	[IdTurno] ASC
)
WHERE ([IdTurno] IS NOT NULL)
WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, SORT_IN_TEMPDB = OFF, DROP_EXISTING = OFF, ONLINE = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
GO

SET ANSI_PADDING ON
GO

CREATE UNIQUE NONCLUSTERED INDEX [UX_Notificacion_Consulta_Tipo] ON [dbo].[Notificacion]
(
	[IdConsulta] ASC,
	[Tipo] ASC
)
WHERE ([IdConsulta] IS NOT NULL)
WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, SORT_IN_TEMPDB = OFF, IGNORE_DUP_KEY = OFF, DROP_EXISTING = OFF, ONLINE = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
GO

CREATE NONCLUSTERED INDEX [IX_Arancel_Prestacion] ON [dbo].[Arancel]
(
	[IdPrestacion] ASC,
	[IdPlan] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, SORT_IN_TEMPDB = OFF, DROP_EXISTING = OFF, ONLINE = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
GO

SET ANSI_PADDING ON
GO

CREATE UNIQUE NONCLUSTERED INDEX [UX_Pago_NumeroFactura] ON [dbo].[Pago]
(
	[NumeroFactura] ASC
)
WHERE ([NumeroFactura] IS NOT NULL)
WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, SORT_IN_TEMPDB = OFF, IGNORE_DUP_KEY = OFF, DROP_EXISTING = OFF, ONLINE = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
GO

CREATE NONCLUSTERED INDEX [IX_Marca_Paciente] ON [dbo].[OdontogramaMarca]
(
	[IdPaciente] ASC
)
WHERE ([FechaBaja] IS NULL)
WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, SORT_IN_TEMPDB = OFF, DROP_EXISTING = OFF, ONLINE = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
GO

SET ANSI_PADDING ON
GO

CREATE UNIQUE NONCLUSTERED INDEX [UX_Marca_PendienteUnica] ON [dbo].[OdontogramaMarca]
(
	[IdPaciente] ASC,
	[NumeroPieza] ASC,
	[Cara] ASC,
	[Tipo] ASC
)
WHERE ([FechaBaja] IS NULL AND [Estado]='ARealizar')
WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, SORT_IN_TEMPDB = OFF, IGNORE_DUP_KEY = OFF, DROP_EXISTING = OFF, ONLINE = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
GO

CREATE NONCLUSTERED INDEX [IX_Consulta_Paciente_Fecha] ON [dbo].[Consulta]
(
	[IdPaciente] ASC,
	[FechaHoraConsulta] DESC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, SORT_IN_TEMPDB = OFF, DROP_EXISTING = OFF, ONLINE = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
GO

CREATE UNIQUE NONCLUSTERED INDEX [UX_Consulta_Turno] ON [dbo].[Consulta]
(
	[IdTurno] ASC
)
WHERE ([IdTurno] IS NOT NULL)
WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, SORT_IN_TEMPDB = OFF, IGNORE_DUP_KEY = OFF, DROP_EXISTING = OFF, ONLINE = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
GO

CREATE NONCLUSTERED INDEX [IX_Antecedente_Paciente] ON [dbo].[AntecedentePaciente]
(
	[IdPaciente] ASC
)
WHERE ([FechaBaja] IS NULL)
WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, SORT_IN_TEMPDB = OFF, DROP_EXISTING = OFF, ONLINE = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
GO

CREATE NONCLUSTERED INDEX [IX_Paciente_ObraSocial] ON [dbo].[Paciente]
(
	[IdObraSocial] ASC,
	[IdPlan] ASC
)WITH (PAD_INDEX = OFF, STATISTICS_NORECOMPUTE = OFF, SORT_IN_TEMPDB = OFF, DROP_EXISTING = OFF, ONLINE = OFF, ALLOW_ROW_LOCKS = ON, ALLOW_PAGE_LOCKS = ON, OPTIMIZE_FOR_SEQUENTIAL_KEY = OFF) ON [PRIMARY]
GO

ALTER TABLE [dbo].[Tarifa] ADD  DEFAULT ((1)) FOR [Activa]
GO

ALTER TABLE [dbo].[ConsultaAclaracion] ADD  CONSTRAINT [DF_ConsultaAclaracion_FechaHora]  DEFAULT (sysdatetime()) FOR [FechaHora]
GO

ALTER TABLE [dbo].[Auditoria] ADD  DEFAULT (sysdatetime()) FOR [FechaHora]
GO

ALTER TABLE [dbo].[HistorialTurno] ADD  DEFAULT (sysdatetime()) FOR [FechaHoraCambio]
GO

ALTER TABLE [dbo].[FirmaConsulta] ADD  DEFAULT (sysdatetime()) FOR [FechaHoraFirma]
GO

ALTER TABLE [dbo].[Notificacion] ADD  DEFAULT (sysdatetime()) FOR [FechaCreacion]
GO

ALTER TABLE [dbo].[Notificacion] ADD  DEFAULT ('Pendiente') FOR [Estado]
GO

ALTER TABLE [dbo].[VersionFormularioMedico] ADD  DEFAULT (sysdatetime()) FOR [FechaCreacion]
GO

ALTER TABLE [dbo].[ListaArancel] ADD  CONSTRAINT [DF_ListaArancel_Usuario]  DEFAULT (CONVERT([int],session_context(N'IdUsuario'))) FOR [IdUsuario]
GO

ALTER TABLE [dbo].[ListaArancel] ADD  CONSTRAINT [DF_ListaArancel_FechaCarga]  DEFAULT (sysdatetime()) FOR [FechaCarga]
GO

ALTER TABLE [dbo].[ObraSocial] ADD  CONSTRAINT [DF_ObraSocial_Activa]  DEFAULT ((1)) FOR [Activa]
GO

ALTER TABLE [dbo].[Usuario] ADD  DEFAULT ((1)) FOR [Activo]
GO

ALTER TABLE [dbo].[Usuario] ADD  CONSTRAINT [DF_Usuario_IntentosFallidos]  DEFAULT ((0)) FOR [IntentosFallidos]
GO

ALTER TABLE [dbo].[Usuario] ADD  CONSTRAINT [DF_Usuario_SelloSeguridad]  DEFAULT (newid()) FOR [SelloSeguridad]
GO

ALTER TABLE [dbo].[Disponibilidad] ADD  DEFAULT ('Disponible') FOR [Estado]
GO

ALTER TABLE [dbo].[Prestacion] ADD  CONSTRAINT [DF_Prestacion_Activa]  DEFAULT ((1)) FOR [Activa]
GO

ALTER TABLE [dbo].[PlanObraSocial] ADD  CONSTRAINT [DF_PlanObraSocial_Activo]  DEFAULT ((1)) FOR [Activo]
GO

ALTER TABLE [dbo].[Turno] ADD  DEFAULT ('Reservado') FOR [EstadoTurno]
GO

ALTER TABLE [dbo].[Turno] ADD  DEFAULT ('Pendiente') FOR [EstadoAsistencia]
GO

ALTER TABLE [dbo].[Turno] ADD  DEFAULT ((0)) FOR [TieneConflictoHorario]
GO

ALTER TABLE [dbo].[Turno] ADD  CONSTRAINT [DF_Turno_EsSobreturno]  DEFAULT ((0)) FOR [EsSobreturno]
GO

ALTER TABLE [dbo].[Pago] ADD  DEFAULT (sysdatetime()) FOR [FechaHoraPago]
GO

ALTER TABLE [dbo].[Pago] ADD  CONSTRAINT [DF_Pago_Estado]  DEFAULT ('Activo') FOR [Estado]
GO

ALTER TABLE [dbo].[OdontogramaMarca] ADD  CONSTRAINT [DF_Marca_Estado]  DEFAULT ('ARealizar') FOR [Estado]
GO

ALTER TABLE [dbo].[OdontogramaMarca] ADD  CONSTRAINT [DF_Marca_FechaRegistro]  DEFAULT (sysdatetime()) FOR [FechaRegistro]
GO

ALTER TABLE [dbo].[OdontogramaGeneral] ADD  CONSTRAINT [DF_OdontogramaGeneral_Fecha]  DEFAULT (sysdatetime()) FOR [FechaActualizacion]
GO

ALTER TABLE [dbo].[Foto] ADD  DEFAULT (sysdatetime()) FOR [FechaCarga]
GO

ALTER TABLE [dbo].[Foto] ADD  CONSTRAINT [DF_Foto_TipoEstudio]  DEFAULT ('Otro') FOR [TipoEstudio]
GO

ALTER TABLE [dbo].[Foto] ADD  CONSTRAINT [DF_Foto_Origen]  DEFAULT ('Presencial') FOR [Origen]
GO

ALTER TABLE [dbo].[ContactoDeuda] ADD  DEFAULT (sysdatetime()) FOR [FechaHora]
GO

ALTER TABLE [dbo].[Consulta] ADD  CONSTRAINT [DF_Consulta_UsuarioRegistro]  DEFAULT (CONVERT([int],session_context(N'IdUsuario'))) FOR [IdUsuarioRegistro]
GO

ALTER TABLE [dbo].[Consulta] ADD  CONSTRAINT [DF_Consulta_FechaHoraRegistro]  DEFAULT (sysdatetime()) FOR [FechaHoraRegistro]
GO

ALTER TABLE [dbo].[Consulta] ADD  CONSTRAINT [DF_Consulta_SinCargo]  DEFAULT ((0)) FOR [SinCargo]
GO

ALTER TABLE [dbo].[ComprobantePago] ADD  DEFAULT (sysdatetime()) FOR [FechaRecepcion]
GO

ALTER TABLE [dbo].[ComprobantePago] ADD  DEFAULT ('Pendiente') FOR [EstadoRevision]
GO

ALTER TABLE [dbo].[Cargo] ADD  DEFAULT (sysdatetime()) FOR [FechaCargo]
GO

ALTER TABLE [dbo].[Cargo] ADD  DEFAULT ('Activo') FOR [Estado]
GO

ALTER TABLE [dbo].[AntecedentePaciente] ADD  CONSTRAINT [DF_Antecedente_EsAlerta]  DEFAULT ((0)) FOR [EsAlerta]
GO

ALTER TABLE [dbo].[AntecedentePaciente] ADD  CONSTRAINT [DF_Antecedente_FechaRegistro]  DEFAULT (sysdatetime()) FOR [FechaRegistro]
GO

ALTER TABLE [dbo].[CuestionarioMedico] ADD  DEFAULT (sysdatetime()) FOR [FechaCompletado]
GO

ALTER TABLE [dbo].[Tarifa]  WITH CHECK ADD  CONSTRAINT [FK_Tarifa_Usuario] FOREIGN KEY([IdUsuario])
REFERENCES [dbo].[Usuario] ([IdUsuario])
GO

ALTER TABLE [dbo].[Tarifa] CHECK CONSTRAINT [FK_Tarifa_Usuario]
GO

ALTER TABLE [dbo].[ConsultaAclaracion]  WITH CHECK ADD  CONSTRAINT [FK_ConsultaAclaracion_Consulta] FOREIGN KEY([IdConsulta])
REFERENCES [dbo].[Consulta] ([IdConsulta])
GO

ALTER TABLE [dbo].[ConsultaAclaracion] CHECK CONSTRAINT [FK_ConsultaAclaracion_Consulta]
GO

ALTER TABLE [dbo].[ConsultaAclaracion]  WITH CHECK ADD  CONSTRAINT [FK_ConsultaAclaracion_Usuario] FOREIGN KEY([IdUsuario])
REFERENCES [dbo].[Usuario] ([IdUsuario])
GO

ALTER TABLE [dbo].[ConsultaAclaracion] CHECK CONSTRAINT [FK_ConsultaAclaracion_Usuario]
GO

ALTER TABLE [dbo].[Auditoria]  WITH CHECK ADD  CONSTRAINT [FK_Auditoria_Usuario] FOREIGN KEY([IdUsuario])
REFERENCES [dbo].[Usuario] ([IdUsuario])
GO

ALTER TABLE [dbo].[Auditoria] CHECK CONSTRAINT [FK_Auditoria_Usuario]
GO

ALTER TABLE [dbo].[HistorialTurno]  WITH CHECK ADD  CONSTRAINT [FK_HistorialTurno_Turno] FOREIGN KEY([IdTurno])
REFERENCES [dbo].[Turno] ([IdTurno])
GO

ALTER TABLE [dbo].[HistorialTurno] CHECK CONSTRAINT [FK_HistorialTurno_Turno]
GO

ALTER TABLE [dbo].[HistorialTurno]  WITH CHECK ADD  CONSTRAINT [FK_HistorialTurno_Usuario] FOREIGN KEY([IdUsuario])
REFERENCES [dbo].[Usuario] ([IdUsuario])
GO

ALTER TABLE [dbo].[HistorialTurno] CHECK CONSTRAINT [FK_HistorialTurno_Usuario]
GO

ALTER TABLE [dbo].[FirmaConsulta]  WITH CHECK ADD  CONSTRAINT [FK_FirmaConsulta_Consulta] FOREIGN KEY([IdConsulta])
REFERENCES [dbo].[Consulta] ([IdConsulta])
GO

ALTER TABLE [dbo].[FirmaConsulta] CHECK CONSTRAINT [FK_FirmaConsulta_Consulta]
GO

ALTER TABLE [dbo].[FirmaConsulta]  WITH CHECK ADD  CONSTRAINT [FK_FirmaConsulta_Usuario] FOREIGN KEY([IdUsuario])
REFERENCES [dbo].[Usuario] ([IdUsuario])
GO

ALTER TABLE [dbo].[FirmaConsulta] CHECK CONSTRAINT [FK_FirmaConsulta_Usuario]
GO

ALTER TABLE [dbo].[Notificacion]  WITH CHECK ADD  CONSTRAINT [FK_Notificacion_Consulta] FOREIGN KEY([IdConsulta])
REFERENCES [dbo].[Consulta] ([IdConsulta])
GO

ALTER TABLE [dbo].[Notificacion] CHECK CONSTRAINT [FK_Notificacion_Consulta]
GO

ALTER TABLE [dbo].[Notificacion]  WITH CHECK ADD  CONSTRAINT [FK_Notificacion_Turno] FOREIGN KEY([IdTurno])
REFERENCES [dbo].[Turno] ([IdTurno])
GO

ALTER TABLE [dbo].[Notificacion] CHECK CONSTRAINT [FK_Notificacion_Turno]
GO

ALTER TABLE [dbo].[Notificacion]  WITH CHECK ADD  CONSTRAINT [FK_Notificacion_Usuario] FOREIGN KEY([IdUsuarioDestino])
REFERENCES [dbo].[Usuario] ([IdUsuario])
GO

ALTER TABLE [dbo].[Notificacion] CHECK CONSTRAINT [FK_Notificacion_Usuario]
GO

ALTER TABLE [dbo].[ListaArancel]  WITH CHECK ADD  CONSTRAINT [FK_ListaArancel_ObraSocial] FOREIGN KEY([IdObraSocial])
REFERENCES [dbo].[ObraSocial] ([IdObraSocial])
GO

ALTER TABLE [dbo].[ListaArancel] CHECK CONSTRAINT [FK_ListaArancel_ObraSocial]
GO

ALTER TABLE [dbo].[ListaArancel]  WITH CHECK ADD  CONSTRAINT [FK_ListaArancel_Usuario] FOREIGN KEY([IdUsuario])
REFERENCES [dbo].[Usuario] ([IdUsuario])
GO

ALTER TABLE [dbo].[ListaArancel] CHECK CONSTRAINT [FK_ListaArancel_Usuario]
GO

ALTER TABLE [dbo].[Procedimiento]  WITH CHECK ADD  CONSTRAINT [FK_Procedimiento_Consulta] FOREIGN KEY([IdConsulta])
REFERENCES [dbo].[Consulta] ([IdConsulta])
GO

ALTER TABLE [dbo].[Procedimiento] CHECK CONSTRAINT [FK_Procedimiento_Consulta]
GO

ALTER TABLE [dbo].[PagoCargo]  WITH CHECK ADD  CONSTRAINT [FK_PagoCargo_Cargo] FOREIGN KEY([IdCargo])
REFERENCES [dbo].[Cargo] ([IdCargo])
GO

ALTER TABLE [dbo].[PagoCargo] CHECK CONSTRAINT [FK_PagoCargo_Cargo]
GO

ALTER TABLE [dbo].[PagoCargo]  WITH CHECK ADD  CONSTRAINT [FK_PagoCargo_Pago] FOREIGN KEY([IdPago])
REFERENCES [dbo].[Pago] ([IdPago])
GO

ALTER TABLE [dbo].[PagoCargo] CHECK CONSTRAINT [FK_PagoCargo_Pago]
GO

ALTER TABLE [dbo].[Disponibilidad]  WITH CHECK ADD  CONSTRAINT [FK_Disponibilidad_Creador] FOREIGN KEY([IdUsuarioCreador])
REFERENCES [dbo].[Usuario] ([IdUsuario])
GO

ALTER TABLE [dbo].[Disponibilidad] CHECK CONSTRAINT [FK_Disponibilidad_Creador]
GO

ALTER TABLE [dbo].[Disponibilidad]  WITH CHECK ADD  CONSTRAINT [FK_Disponibilidad_Odontologa] FOREIGN KEY([IdOdontologa])
REFERENCES [dbo].[Usuario] ([IdUsuario])
GO

ALTER TABLE [dbo].[Disponibilidad] CHECK CONSTRAINT [FK_Disponibilidad_Odontologa]
GO

ALTER TABLE [dbo].[Prestacion]  WITH CHECK ADD  CONSTRAINT [FK_Prestacion_ObraSocial] FOREIGN KEY([IdObraSocial])
REFERENCES [dbo].[ObraSocial] ([IdObraSocial])
GO

ALTER TABLE [dbo].[Prestacion] CHECK CONSTRAINT [FK_Prestacion_ObraSocial]
GO

ALTER TABLE [dbo].[Arancel]  WITH CHECK ADD  CONSTRAINT [FK_Arancel_Lista] FOREIGN KEY([IdLista], [IdObraSocial])
REFERENCES [dbo].[ListaArancel] ([IdLista], [IdObraSocial])
ON DELETE CASCADE
GO

ALTER TABLE [dbo].[Arancel] CHECK CONSTRAINT [FK_Arancel_Lista]
GO

ALTER TABLE [dbo].[Arancel]  WITH CHECK ADD  CONSTRAINT [FK_Arancel_Plan] FOREIGN KEY([IdPlan], [IdObraSocial])
REFERENCES [dbo].[PlanObraSocial] ([IdPlan], [IdObraSocial])
GO

ALTER TABLE [dbo].[Arancel] CHECK CONSTRAINT [FK_Arancel_Plan]
GO

ALTER TABLE [dbo].[Arancel]  WITH CHECK ADD  CONSTRAINT [FK_Arancel_Prestacion] FOREIGN KEY([IdPrestacion], [IdObraSocial])
REFERENCES [dbo].[Prestacion] ([IdPrestacion], [IdObraSocial])
GO

ALTER TABLE [dbo].[Arancel] CHECK CONSTRAINT [FK_Arancel_Prestacion]
GO

ALTER TABLE [dbo].[PlanObraSocial]  WITH CHECK ADD  CONSTRAINT [FK_PlanObraSocial_ObraSocial] FOREIGN KEY([IdObraSocial])
REFERENCES [dbo].[ObraSocial] ([IdObraSocial])
GO

ALTER TABLE [dbo].[PlanObraSocial] CHECK CONSTRAINT [FK_PlanObraSocial_ObraSocial]
GO

ALTER TABLE [dbo].[Turno]  WITH CHECK ADD  CONSTRAINT [FK_Turno_Odontologa] FOREIGN KEY([IdOdontologa])
REFERENCES [dbo].[Usuario] ([IdUsuario])
GO

ALTER TABLE [dbo].[Turno] CHECK CONSTRAINT [FK_Turno_Odontologa]
GO

ALTER TABLE [dbo].[Turno]  WITH CHECK ADD  CONSTRAINT [FK_Turno_Paciente] FOREIGN KEY([IdPaciente])
REFERENCES [dbo].[Paciente] ([IdPaciente])
GO

ALTER TABLE [dbo].[Turno] CHECK CONSTRAINT [FK_Turno_Paciente]
GO

ALTER TABLE [dbo].[Turno]  WITH CHECK ADD  CONSTRAINT [FK_Turno_UsuarioConfirma] FOREIGN KEY([IdUsuarioConfirmaConsulta])
REFERENCES [dbo].[Usuario] ([IdUsuario])
GO

ALTER TABLE [dbo].[Turno] CHECK CONSTRAINT [FK_Turno_UsuarioConfirma]
GO

ALTER TABLE [dbo].[Turno]  WITH CHECK ADD  CONSTRAINT [FK_Turno_UsuarioLlegada] FOREIGN KEY([IdUsuarioRegistroLlegada])
REFERENCES [dbo].[Usuario] ([IdUsuario])
GO

ALTER TABLE [dbo].[Turno] CHECK CONSTRAINT [FK_Turno_UsuarioLlegada]
GO

ALTER TABLE [dbo].[Pago]  WITH CHECK ADD  CONSTRAINT [FK_Pago_Paciente] FOREIGN KEY([IdPaciente])
REFERENCES [dbo].[Paciente] ([IdPaciente])
GO

ALTER TABLE [dbo].[Pago] CHECK CONSTRAINT [FK_Pago_Paciente]
GO

ALTER TABLE [dbo].[Pago]  WITH CHECK ADD  CONSTRAINT [FK_Pago_Usuario] FOREIGN KEY([IdUsuario])
REFERENCES [dbo].[Usuario] ([IdUsuario])
GO

ALTER TABLE [dbo].[Pago] CHECK CONSTRAINT [FK_Pago_Usuario]
GO

ALTER TABLE [dbo].[OdontogramaMarca]  WITH CHECK ADD  CONSTRAINT [FK_Marca_ConsultaMismoPaciente] FOREIGN KEY([IdConsulta], [IdPaciente])
REFERENCES [dbo].[Consulta] ([IdConsulta], [IdPaciente])
GO

ALTER TABLE [dbo].[OdontogramaMarca] CHECK CONSTRAINT [FK_Marca_ConsultaMismoPaciente]
GO

ALTER TABLE [dbo].[OdontogramaMarca]  WITH CHECK ADD  CONSTRAINT [FK_Marca_Paciente] FOREIGN KEY([IdPaciente])
REFERENCES [dbo].[Paciente] ([IdPaciente])
GO

ALTER TABLE [dbo].[OdontogramaMarca] CHECK CONSTRAINT [FK_Marca_Paciente]
GO

ALTER TABLE [dbo].[OdontogramaMarca]  WITH CHECK ADD  CONSTRAINT [FK_Marca_Pieza] FOREIGN KEY([NumeroPieza])
REFERENCES [dbo].[PiezaDental] ([NumeroPieza])
GO

ALTER TABLE [dbo].[OdontogramaMarca] CHECK CONSTRAINT [FK_Marca_Pieza]
GO

ALTER TABLE [dbo].[OdontogramaMarca]  WITH CHECK ADD  CONSTRAINT [FK_Marca_Usuario] FOREIGN KEY([IdUsuario])
REFERENCES [dbo].[Usuario] ([IdUsuario])
GO

ALTER TABLE [dbo].[OdontogramaMarca] CHECK CONSTRAINT [FK_Marca_Usuario]
GO

ALTER TABLE [dbo].[OdontogramaMarca]  WITH CHECK ADD  CONSTRAINT [FK_Marca_UsuarioBaja] FOREIGN KEY([IdUsuarioBaja])
REFERENCES [dbo].[Usuario] ([IdUsuario])
GO

ALTER TABLE [dbo].[OdontogramaMarca] CHECK CONSTRAINT [FK_Marca_UsuarioBaja]
GO

ALTER TABLE [dbo].[OdontogramaMarca]  WITH CHECK ADD  CONSTRAINT [FK_Marca_UsuarioRealizado] FOREIGN KEY([IdUsuarioRealizado])
REFERENCES [dbo].[Usuario] ([IdUsuario])
GO

ALTER TABLE [dbo].[OdontogramaMarca] CHECK CONSTRAINT [FK_Marca_UsuarioRealizado]
GO

ALTER TABLE [dbo].[OdontogramaGeneral]  WITH CHECK ADD  CONSTRAINT [FK_OdontogramaGeneral_Paciente] FOREIGN KEY([IdPaciente])
REFERENCES [dbo].[Paciente] ([IdPaciente])
GO

ALTER TABLE [dbo].[OdontogramaGeneral] CHECK CONSTRAINT [FK_OdontogramaGeneral_Paciente]
GO

ALTER TABLE [dbo].[OdontogramaGeneral]  WITH CHECK ADD  CONSTRAINT [FK_OdontogramaGeneral_Usuario] FOREIGN KEY([IdUsuarioActualizacion])
REFERENCES [dbo].[Usuario] ([IdUsuario])
GO

ALTER TABLE [dbo].[OdontogramaGeneral] CHECK CONSTRAINT [FK_OdontogramaGeneral_Usuario]
GO

ALTER TABLE [dbo].[Foto]  WITH CHECK ADD  CONSTRAINT [FK_Foto_Consulta] FOREIGN KEY([IdConsulta])
REFERENCES [dbo].[Consulta] ([IdConsulta])
GO

ALTER TABLE [dbo].[Foto] CHECK CONSTRAINT [FK_Foto_Consulta]
GO

ALTER TABLE [dbo].[Foto]  WITH CHECK ADD  CONSTRAINT [FK_Foto_ConsultaMismoPaciente] FOREIGN KEY([IdConsulta], [IdPaciente])
REFERENCES [dbo].[Consulta] ([IdConsulta], [IdPaciente])
GO

ALTER TABLE [dbo].[Foto] CHECK CONSTRAINT [FK_Foto_ConsultaMismoPaciente]
GO

ALTER TABLE [dbo].[Foto]  WITH CHECK ADD  CONSTRAINT [FK_Foto_Paciente] FOREIGN KEY([IdPaciente])
REFERENCES [dbo].[Paciente] ([IdPaciente])
GO

ALTER TABLE [dbo].[Foto] CHECK CONSTRAINT [FK_Foto_Paciente]
GO

ALTER TABLE [dbo].[Foto]  WITH CHECK ADD  CONSTRAINT [FK_Foto_Usuario] FOREIGN KEY([IdUsuario])
REFERENCES [dbo].[Usuario] ([IdUsuario])
GO

ALTER TABLE [dbo].[Foto] CHECK CONSTRAINT [FK_Foto_Usuario]
GO

ALTER TABLE [dbo].[ContactoDeuda]  WITH CHECK ADD  CONSTRAINT [FK_ContactoDeuda_Paciente] FOREIGN KEY([IdPaciente])
REFERENCES [dbo].[Paciente] ([IdPaciente])
GO

ALTER TABLE [dbo].[ContactoDeuda] CHECK CONSTRAINT [FK_ContactoDeuda_Paciente]
GO

ALTER TABLE [dbo].[ContactoDeuda]  WITH CHECK ADD  CONSTRAINT [FK_ContactoDeuda_Usuario] FOREIGN KEY([IdUsuario])
REFERENCES [dbo].[Usuario] ([IdUsuario])
GO

ALTER TABLE [dbo].[ContactoDeuda] CHECK CONSTRAINT [FK_ContactoDeuda_Usuario]
GO

ALTER TABLE [dbo].[Consulta]  WITH CHECK ADD  CONSTRAINT [FK_Consulta_Odontologa] FOREIGN KEY([IdOdontologa])
REFERENCES [dbo].[Usuario] ([IdUsuario])
GO

ALTER TABLE [dbo].[Consulta] CHECK CONSTRAINT [FK_Consulta_Odontologa]
GO

ALTER TABLE [dbo].[Consulta]  WITH CHECK ADD  CONSTRAINT [FK_Consulta_Paciente] FOREIGN KEY([IdPaciente])
REFERENCES [dbo].[Paciente] ([IdPaciente])
GO

ALTER TABLE [dbo].[Consulta] CHECK CONSTRAINT [FK_Consulta_Paciente]
GO

ALTER TABLE [dbo].[Consulta]  WITH CHECK ADD  CONSTRAINT [FK_Consulta_TurnoMismoPaciente] FOREIGN KEY([IdTurno], [IdPaciente])
REFERENCES [dbo].[Turno] ([IdTurno], [IdPaciente])
GO

ALTER TABLE [dbo].[Consulta] CHECK CONSTRAINT [FK_Consulta_TurnoMismoPaciente]
GO

ALTER TABLE [dbo].[Consulta]  WITH CHECK ADD  CONSTRAINT [FK_Consulta_UsuarioRegistro] FOREIGN KEY([IdUsuarioRegistro])
REFERENCES [dbo].[Usuario] ([IdUsuario])
GO

ALTER TABLE [dbo].[Consulta] CHECK CONSTRAINT [FK_Consulta_UsuarioRegistro]
GO

ALTER TABLE [dbo].[ComprobantePago]  WITH CHECK ADD  CONSTRAINT [FK_Comprobante_Paciente] FOREIGN KEY([IdPaciente])
REFERENCES [dbo].[Paciente] ([IdPaciente])
GO

ALTER TABLE [dbo].[ComprobantePago] CHECK CONSTRAINT [FK_Comprobante_Paciente]
GO

ALTER TABLE [dbo].[ComprobantePago]  WITH CHECK ADD  CONSTRAINT [FK_Comprobante_Pago] FOREIGN KEY([IdPago])
REFERENCES [dbo].[Pago] ([IdPago])
GO

ALTER TABLE [dbo].[ComprobantePago] CHECK CONSTRAINT [FK_Comprobante_Pago]
GO

ALTER TABLE [dbo].[ComprobantePago]  WITH CHECK ADD  CONSTRAINT [FK_Comprobante_PagoMismoPaciente] FOREIGN KEY([IdPago], [IdPaciente])
REFERENCES [dbo].[Pago] ([IdPago], [IdPaciente])
GO

ALTER TABLE [dbo].[ComprobantePago] CHECK CONSTRAINT [FK_Comprobante_PagoMismoPaciente]
GO

ALTER TABLE [dbo].[ComprobantePago]  WITH CHECK ADD  CONSTRAINT [FK_Comprobante_UsuarioRevision] FOREIGN KEY([IdUsuarioRevision])
REFERENCES [dbo].[Usuario] ([IdUsuario])
GO

ALTER TABLE [dbo].[ComprobantePago] CHECK CONSTRAINT [FK_Comprobante_UsuarioRevision]
GO

ALTER TABLE [dbo].[Cargo]  WITH CHECK ADD  CONSTRAINT [FK_Cargo_Consulta] FOREIGN KEY([IdConsulta])
REFERENCES [dbo].[Consulta] ([IdConsulta])
GO

ALTER TABLE [dbo].[Cargo] CHECK CONSTRAINT [FK_Cargo_Consulta]
GO

ALTER TABLE [dbo].[Cargo]  WITH CHECK ADD  CONSTRAINT [FK_Cargo_ConsultaMismoPaciente] FOREIGN KEY([IdConsulta], [IdPaciente])
REFERENCES [dbo].[Consulta] ([IdConsulta], [IdPaciente])
GO

ALTER TABLE [dbo].[Cargo] CHECK CONSTRAINT [FK_Cargo_ConsultaMismoPaciente]
GO

ALTER TABLE [dbo].[Cargo]  WITH CHECK ADD  CONSTRAINT [FK_Cargo_Paciente] FOREIGN KEY([IdPaciente])
REFERENCES [dbo].[Paciente] ([IdPaciente])
GO

ALTER TABLE [dbo].[Cargo] CHECK CONSTRAINT [FK_Cargo_Paciente]
GO

ALTER TABLE [dbo].[Cargo]  WITH CHECK ADD  CONSTRAINT [FK_Cargo_Tarifa] FOREIGN KEY([IdTarifa])
REFERENCES [dbo].[Tarifa] ([IdTarifa])
GO

ALTER TABLE [dbo].[Cargo] CHECK CONSTRAINT [FK_Cargo_Tarifa]
GO

ALTER TABLE [dbo].[Cargo]  WITH CHECK ADD  CONSTRAINT [FK_Cargo_Usuario] FOREIGN KEY([IdUsuarioCreador])
REFERENCES [dbo].[Usuario] ([IdUsuario])
GO

ALTER TABLE [dbo].[Cargo] CHECK CONSTRAINT [FK_Cargo_Usuario]
GO

ALTER TABLE [dbo].[AntecedentePaciente]  WITH CHECK ADD  CONSTRAINT [FK_Antecedente_Paciente] FOREIGN KEY([IdPaciente])
REFERENCES [dbo].[Paciente] ([IdPaciente])
GO

ALTER TABLE [dbo].[AntecedentePaciente] CHECK CONSTRAINT [FK_Antecedente_Paciente]
GO

ALTER TABLE [dbo].[AntecedentePaciente]  WITH CHECK ADD  CONSTRAINT [FK_Antecedente_Usuario] FOREIGN KEY([IdUsuario])
REFERENCES [dbo].[Usuario] ([IdUsuario])
GO

ALTER TABLE [dbo].[AntecedentePaciente] CHECK CONSTRAINT [FK_Antecedente_Usuario]
GO

ALTER TABLE [dbo].[AntecedentePaciente]  WITH CHECK ADD  CONSTRAINT [FK_Antecedente_UsuarioBaja] FOREIGN KEY([IdUsuarioBaja])
REFERENCES [dbo].[Usuario] ([IdUsuario])
GO

ALTER TABLE [dbo].[AntecedentePaciente] CHECK CONSTRAINT [FK_Antecedente_UsuarioBaja]
GO

ALTER TABLE [dbo].[Paciente]  WITH CHECK ADD  CONSTRAINT [FK_Paciente_ObraSocial] FOREIGN KEY([IdObraSocial])
REFERENCES [dbo].[ObraSocial] ([IdObraSocial])
GO

ALTER TABLE [dbo].[Paciente] CHECK CONSTRAINT [FK_Paciente_ObraSocial]
GO

ALTER TABLE [dbo].[Paciente]  WITH CHECK ADD  CONSTRAINT [FK_Paciente_Plan] FOREIGN KEY([IdPlan], [IdObraSocial])
REFERENCES [dbo].[PlanObraSocial] ([IdPlan], [IdObraSocial])
GO

ALTER TABLE [dbo].[Paciente] CHECK CONSTRAINT [FK_Paciente_Plan]
GO

ALTER TABLE [dbo].[CuestionarioMedico]  WITH CHECK ADD  CONSTRAINT [FK_Cuestionario_Paciente] FOREIGN KEY([IdPaciente])
REFERENCES [dbo].[Paciente] ([IdPaciente])
GO

ALTER TABLE [dbo].[CuestionarioMedico] CHECK CONSTRAINT [FK_Cuestionario_Paciente]
GO

ALTER TABLE [dbo].[CuestionarioMedico]  WITH CHECK ADD  CONSTRAINT [FK_Cuestionario_Version] FOREIGN KEY([IdVersionFormulario])
REFERENCES [dbo].[VersionFormularioMedico] ([IdVersionFormulario])
GO

ALTER TABLE [dbo].[CuestionarioMedico] CHECK CONSTRAINT [FK_Cuestionario_Version]
GO

ALTER TABLE [dbo].[Tarifa]  WITH CHECK ADD  CONSTRAINT [CK_Tarifa_Importe] CHECK  (([Importe]>=(0)))
GO

ALTER TABLE [dbo].[Tarifa] CHECK CONSTRAINT [CK_Tarifa_Importe]
GO

ALTER TABLE [dbo].[Tarifa]  WITH CHECK ADD  CONSTRAINT [CK_Tarifa_Vigencia] CHECK  (([FechaVigenciaHasta] IS NULL OR [FechaVigenciaHasta]>=[FechaVigenciaDesde]))
GO

ALTER TABLE [dbo].[Tarifa] CHECK CONSTRAINT [CK_Tarifa_Vigencia]
GO

ALTER TABLE [dbo].[ConsultaAclaracion]  WITH CHECK ADD  CONSTRAINT [CK_ConsultaAclaracion_Texto] CHECK  ((len(ltrim(rtrim([Texto])))>(0)))
GO

ALTER TABLE [dbo].[ConsultaAclaracion] CHECK CONSTRAINT [CK_ConsultaAclaracion_Texto]
GO

ALTER TABLE [dbo].[Notificacion]  WITH CHECK ADD CHECK  (([Estado]='Resuelta' OR [Estado]='Revisada' OR [Estado]='Pendiente'))
GO

ALTER TABLE [dbo].[Notificacion]  WITH CHECK ADD  CONSTRAINT [CK_Notificacion_Destino] CHECK  (([IdUsuarioDestino] IS NOT NULL OR [RolDestino] IS NOT NULL))
GO

ALTER TABLE [dbo].[Notificacion] CHECK CONSTRAINT [CK_Notificacion_Destino]
GO

ALTER TABLE [dbo].[Notificacion]  WITH CHECK ADD  CONSTRAINT [CK_Notificacion_Referencia] CHECK  (([IdConsulta] IS NOT NULL OR [IdTurno] IS NOT NULL))
GO

ALTER TABLE [dbo].[Notificacion] CHECK CONSTRAINT [CK_Notificacion_Referencia]
GO

ALTER TABLE [dbo].[Notificacion]  WITH CHECK ADD  CONSTRAINT [CK_Notificacion_RolDestino] CHECK  (([RolDestino]='Recepcionista' OR [RolDestino]='Odontologa'))
GO

ALTER TABLE [dbo].[Notificacion] CHECK CONSTRAINT [CK_Notificacion_RolDestino]
GO

ALTER TABLE [dbo].[PiezaDental]  WITH CHECK ADD  CONSTRAINT [CK_PiezaDental_Denticion] CHECK  (([Denticion]='Temporal' OR [Denticion]='Permanente'))
GO

ALTER TABLE [dbo].[PiezaDental] CHECK CONSTRAINT [CK_PiezaDental_Denticion]
GO

ALTER TABLE [dbo].[PiezaDental]  WITH CHECK ADD  CONSTRAINT [CK_PiezaDental_Numero] CHECK  (([NumeroPieza]/(10)=[Cuadrante] AND ([Cuadrante]>=(1) AND [Cuadrante]<=(4) AND ([NumeroPieza]%(10)>=(1) AND [NumeroPieza]%(10)<=(8)) AND [Denticion]='Permanente' OR [Cuadrante]>=(5) AND [Cuadrante]<=(8) AND ([NumeroPieza]%(10)>=(1) AND [NumeroPieza]%(10)<=(5)) AND [Denticion]='Temporal')))
GO

ALTER TABLE [dbo].[PiezaDental] CHECK CONSTRAINT [CK_PiezaDental_Numero]
GO

ALTER TABLE [dbo].[VersionFormularioMedico]  WITH CHECK ADD CHECK  (([Estado]='Retirada' OR [Estado]='Vigente' OR [Estado]='Borrador'))
GO

ALTER TABLE [dbo].[VersionFormularioMedico]  WITH CHECK ADD  CONSTRAINT [CK_VersionFormulario_DefinicionJson] CHECK  (([Definicion] IS NULL OR isjson([Definicion])=(1)))
GO

ALTER TABLE [dbo].[VersionFormularioMedico] CHECK CONSTRAINT [CK_VersionFormulario_DefinicionJson]
GO

ALTER TABLE [dbo].[ListaArancel]  WITH CHECK ADD  CONSTRAINT [CK_ListaArancel_Nombre] CHECK  ((len(ltrim(rtrim([Nombre])))>(0)))
GO

ALTER TABLE [dbo].[ListaArancel] CHECK CONSTRAINT [CK_ListaArancel_Nombre]
GO

ALTER TABLE [dbo].[ObraSocial]  WITH CHECK ADD  CONSTRAINT [CK_ObraSocial_Nombre] CHECK  ((len(ltrim(rtrim([Nombre])))>(0)))
GO

ALTER TABLE [dbo].[ObraSocial] CHECK CONSTRAINT [CK_ObraSocial_Nombre]
GO

ALTER TABLE [dbo].[Usuario]  WITH CHECK ADD CHECK  (([Rol]='Recepcionista' OR [Rol]='Odontologa'))
GO

ALTER TABLE [dbo].[Usuario]  WITH CHECK ADD  CONSTRAINT [CK_Usuario_IntentosFallidos] CHECK  (([IntentosFallidos]>=(0)))
GO

ALTER TABLE [dbo].[Usuario] CHECK CONSTRAINT [CK_Usuario_IntentosFallidos]
GO

ALTER TABLE [dbo].[PagoCargo]  WITH CHECK ADD  CONSTRAINT [CK_PagoCargo_Importe] CHECK  (([ImporteAplicado]>(0)))
GO

ALTER TABLE [dbo].[PagoCargo] CHECK CONSTRAINT [CK_PagoCargo_Importe]
GO

ALTER TABLE [dbo].[Disponibilidad]  WITH CHECK ADD CHECK  (([Estado]='Bloqueada' OR [Estado]='Disponible'))
GO

ALTER TABLE [dbo].[Disponibilidad]  WITH CHECK ADD  CONSTRAINT [CK_Disponibilidad_Horario] CHECK  (([FechaHoraFin]>[FechaHoraInicio]))
GO

ALTER TABLE [dbo].[Disponibilidad] CHECK CONSTRAINT [CK_Disponibilidad_Horario]
GO

ALTER TABLE [dbo].[Prestacion]  WITH CHECK ADD  CONSTRAINT [CK_Prestacion_Codigo] CHECK  ((len(ltrim(rtrim([Codigo])))>(0)))
GO

ALTER TABLE [dbo].[Prestacion] CHECK CONSTRAINT [CK_Prestacion_Codigo]
GO

ALTER TABLE [dbo].[Prestacion]  WITH CHECK ADD  CONSTRAINT [CK_Prestacion_Descripcion] CHECK  ((len(ltrim(rtrim([Descripcion])))>(0)))
GO

ALTER TABLE [dbo].[Prestacion] CHECK CONSTRAINT [CK_Prestacion_Descripcion]
GO

ALTER TABLE [dbo].[Arancel]  WITH CHECK ADD  CONSTRAINT [CK_Arancel_Importe] CHECK  (([Importe]>=(0)))
GO

ALTER TABLE [dbo].[Arancel] CHECK CONSTRAINT [CK_Arancel_Importe]
GO

ALTER TABLE [dbo].[PlanObraSocial]  WITH CHECK ADD  CONSTRAINT [CK_PlanObraSocial_Edades] CHECK  (([EdadMinima] IS NULL OR [EdadMaxima] IS NULL OR [EdadMinima]<=[EdadMaxima]))
GO

ALTER TABLE [dbo].[PlanObraSocial] CHECK CONSTRAINT [CK_PlanObraSocial_Edades]
GO

ALTER TABLE [dbo].[PlanObraSocial]  WITH CHECK ADD  CONSTRAINT [CK_PlanObraSocial_Nombre] CHECK  ((len(ltrim(rtrim([Nombre])))>(0)))
GO

ALTER TABLE [dbo].[PlanObraSocial] CHECK CONSTRAINT [CK_PlanObraSocial_Nombre]
GO

ALTER TABLE [dbo].[Turno]  WITH CHECK ADD CHECK  (([EstadoAsistencia]='Tardanza' OR [EstadoAsistencia]='Ausente' OR [EstadoAsistencia]='Presente' OR [EstadoAsistencia]='Pendiente'))
GO

ALTER TABLE [dbo].[Turno]  WITH CHECK ADD CHECK  (([EstadoTurno]='Cancelado' OR [EstadoTurno]='Reservado'))
GO

ALTER TABLE [dbo].[Turno]  WITH CHECK ADD  CONSTRAINT [CK_Turno_AsistenciaLlegada] CHECK  ((NOT ([EstadoAsistencia]='Tardanza' OR [EstadoAsistencia]='Presente') OR [HoraLlegada] IS NOT NULL))
GO

ALTER TABLE [dbo].[Turno] CHECK CONSTRAINT [CK_Turno_AsistenciaLlegada]
GO

ALTER TABLE [dbo].[Turno]  WITH CHECK ADD  CONSTRAINT [CK_Turno_ConfirmacionConsulta] CHECK  (([ConsultaRealizada] IS NULL OR [ConsultaRealizada]=(0) OR [ConsultaRealizada]=(1) AND [IdUsuarioConfirmaConsulta] IS NOT NULL AND [FechaHoraConfirmacionConsulta] IS NOT NULL))
GO

ALTER TABLE [dbo].[Turno] CHECK CONSTRAINT [CK_Turno_ConfirmacionConsulta]
GO

ALTER TABLE [dbo].[Turno]  WITH CHECK ADD  CONSTRAINT [CK_Turno_ConfirmacionRequiereLlegada] CHECK  (([ConsultaRealizada] IS NULL OR [ConsultaRealizada]=(0) OR ([EstadoAsistencia]='Tardanza' OR [EstadoAsistencia]='Presente')))
GO

ALTER TABLE [dbo].[Turno] CHECK CONSTRAINT [CK_Turno_ConfirmacionRequiereLlegada]
GO

ALTER TABLE [dbo].[Turno]  WITH CHECK ADD  CONSTRAINT [CK_Turno_Horario] CHECK  (([FechaHoraFin]>[FechaHoraInicio]))
GO

ALTER TABLE [dbo].[Turno] CHECK CONSTRAINT [CK_Turno_Horario]
GO

ALTER TABLE [dbo].[Turno]  WITH CHECK ADD  CONSTRAINT [CK_Turno_RegistroLlegada] CHECK  (([HoraLlegada] IS NULL AND [IdUsuarioRegistroLlegada] IS NULL OR [HoraLlegada] IS NOT NULL AND [IdUsuarioRegistroLlegada] IS NOT NULL))
GO

ALTER TABLE [dbo].[Turno] CHECK CONSTRAINT [CK_Turno_RegistroLlegada]
GO

ALTER TABLE [dbo].[Pago]  WITH CHECK ADD CHECK  (([MetodoPago]='Transferencia' OR [MetodoPago]='Efectivo'))
GO

ALTER TABLE [dbo].[Pago]  WITH CHECK ADD  CONSTRAINT [CK_Pago_Anulacion] CHECK  (([Estado]='Activo' AND [MotivoAnulacion] IS NULL OR [Estado]='Anulado' AND [MotivoAnulacion] IS NOT NULL AND len(ltrim(rtrim([MotivoAnulacion])))>(0)))
GO

ALTER TABLE [dbo].[Pago] CHECK CONSTRAINT [CK_Pago_Anulacion]
GO

ALTER TABLE [dbo].[Pago]  WITH CHECK ADD  CONSTRAINT [CK_Pago_Estado] CHECK  (([Estado]='Anulado' OR [Estado]='Activo'))
GO

ALTER TABLE [dbo].[Pago] CHECK CONSTRAINT [CK_Pago_Estado]
GO

ALTER TABLE [dbo].[Pago]  WITH CHECK ADD  CONSTRAINT [CK_Pago_Factura] CHECK  (([NumeroFactura] IS NULL AND [FechaFactura] IS NULL AND [RutaFactura] IS NULL OR [NumeroFactura] IS NOT NULL AND [FechaFactura] IS NOT NULL))
GO

ALTER TABLE [dbo].[Pago] CHECK CONSTRAINT [CK_Pago_Factura]
GO

ALTER TABLE [dbo].[Pago]  WITH CHECK ADD  CONSTRAINT [CK_Pago_Importe] CHECK  (([Importe]>(0)))
GO

ALTER TABLE [dbo].[Pago] CHECK CONSTRAINT [CK_Pago_Importe]
GO

ALTER TABLE [dbo].[OdontogramaMarca]  WITH CHECK ADD  CONSTRAINT [CK_Marca_Baja] CHECK  (([FechaBaja] IS NULL AND [IdUsuarioBaja] IS NULL OR [FechaBaja] IS NOT NULL AND [IdUsuarioBaja] IS NOT NULL))
GO

ALTER TABLE [dbo].[OdontogramaMarca] CHECK CONSTRAINT [CK_Marca_Baja]
GO

ALTER TABLE [dbo].[OdontogramaMarca]  WITH CHECK ADD  CONSTRAINT [CK_Marca_Cara] CHECK  (([Cara]='Distal' OR [Cara]='Mesial' OR [Cara]='Lingual' OR [Cara]='Vestibular' OR [Cara]='Oclusal'))
GO

ALTER TABLE [dbo].[OdontogramaMarca] CHECK CONSTRAINT [CK_Marca_Cara]
GO

ALTER TABLE [dbo].[OdontogramaMarca]  WITH CHECK ADD  CONSTRAINT [CK_Marca_CaraSegunTipo] CHECK  (([Cara] IS NULL OR ([Tipo]='Otro' OR [Tipo]='Caries')))
GO

ALTER TABLE [dbo].[OdontogramaMarca] CHECK CONSTRAINT [CK_Marca_CaraSegunTipo]
GO

ALTER TABLE [dbo].[OdontogramaMarca]  WITH CHECK ADD  CONSTRAINT [CK_Marca_DetalleOtro] CHECK  (([Tipo]<>'Otro' OR nullif(ltrim(rtrim([Detalle])),N'') IS NOT NULL))
GO

ALTER TABLE [dbo].[OdontogramaMarca] CHECK CONSTRAINT [CK_Marca_DetalleOtro]
GO

ALTER TABLE [dbo].[OdontogramaMarca]  WITH CHECK ADD  CONSTRAINT [CK_Marca_Estado] CHECK  (([Estado]='Realizado' OR [Estado]='ARealizar'))
GO

ALTER TABLE [dbo].[OdontogramaMarca] CHECK CONSTRAINT [CK_Marca_Estado]
GO

ALTER TABLE [dbo].[OdontogramaMarca]  WITH CHECK ADD  CONSTRAINT [CK_Marca_Pieza] CHECK  (([Tipo]='Limpieza' AND [NumeroPieza] IS NULL AND [Cara] IS NULL OR [Tipo]<>'Limpieza' AND [NumeroPieza] IS NOT NULL))
GO

ALTER TABLE [dbo].[OdontogramaMarca] CHECK CONSTRAINT [CK_Marca_Pieza]
GO

ALTER TABLE [dbo].[OdontogramaMarca]  WITH CHECK ADD  CONSTRAINT [CK_Marca_Realizado] CHECK  (([Estado]='ARealizar' AND [FechaRealizado] IS NULL AND [IdUsuarioRealizado] IS NULL OR [Estado]='Realizado' AND [FechaRealizado] IS NOT NULL AND [IdUsuarioRealizado] IS NOT NULL))
GO

ALTER TABLE [dbo].[OdontogramaMarca] CHECK CONSTRAINT [CK_Marca_Realizado]
GO

ALTER TABLE [dbo].[OdontogramaMarca]  WITH CHECK ADD  CONSTRAINT [CK_Marca_Tipo] CHECK  (([Tipo]='Otro' OR [Tipo]='Endodoncia' OR [Tipo]='Limpieza' OR [Tipo]='Extraccion' OR [Tipo]='Caries'))
GO

ALTER TABLE [dbo].[OdontogramaMarca] CHECK CONSTRAINT [CK_Marca_Tipo]
GO

ALTER TABLE [dbo].[Foto]  WITH CHECK ADD  CONSTRAINT [CK_Foto_Origen] CHECK  (([Origen]='Mail' OR [Origen]='Presencial'))
GO

ALTER TABLE [dbo].[Foto] CHECK CONSTRAINT [CK_Foto_Origen]
GO

ALTER TABLE [dbo].[Foto]  WITH CHECK ADD  CONSTRAINT [CK_Foto_TipoEstudio] CHECK  (([TipoEstudio]='Otro' OR [TipoEstudio]='Espinograma' OR [TipoEstudio]='Resonancia' OR [TipoEstudio]='Laminografia' OR [TipoEstudio]='Cefalometrico' OR [TipoEstudio]='Telerradiografia' OR [TipoEstudio]='Panoramica' OR [TipoEstudio]='Radiografia' OR [TipoEstudio]='Extraoral' OR [TipoEstudio]='Intraoral'))
GO

ALTER TABLE [dbo].[Foto] CHECK CONSTRAINT [CK_Foto_TipoEstudio]
GO

ALTER TABLE [dbo].[ContactoDeuda]  WITH CHECK ADD CHECK  (([MedioContacto]='Otro' OR [MedioContacto]='Presencial' OR [MedioContacto]='Email' OR [MedioContacto]='Telefono'))
GO

ALTER TABLE [dbo].[Consulta]  WITH CHECK ADD  CONSTRAINT [CK_Consulta_SinCargo] CHECK  (([SinCargo]=(0) AND [MotivoSinCargo] IS NULL OR [SinCargo]=(1) AND [MotivoSinCargo] IS NOT NULL AND len(ltrim(rtrim([MotivoSinCargo])))>(0)))
GO

ALTER TABLE [dbo].[Consulta] CHECK CONSTRAINT [CK_Consulta_SinCargo]
GO

ALTER TABLE [dbo].[ComprobantePago]  WITH CHECK ADD CHECK  (([EstadoRevision]='Rechazado' OR [EstadoRevision]='Verificado' OR [EstadoRevision]='Pendiente'))
GO

ALTER TABLE [dbo].[Cargo]  WITH CHECK ADD CHECK  (([Estado]='Anulado' OR [Estado]='Activo'))
GO

ALTER TABLE [dbo].[Cargo]  WITH CHECK ADD  CONSTRAINT [CK_Cargo_Anulacion] CHECK  (([Estado]='Activo' AND [MotivoAnulacion] IS NULL OR [Estado]='Anulado' AND [MotivoAnulacion] IS NOT NULL AND len(ltrim(rtrim([MotivoAnulacion])))>(0)))
GO

ALTER TABLE [dbo].[Cargo] CHECK CONSTRAINT [CK_Cargo_Anulacion]
GO

ALTER TABLE [dbo].[Cargo]  WITH CHECK ADD  CONSTRAINT [CK_Cargo_Importe] CHECK  (([Importe]>=(0)))
GO

ALTER TABLE [dbo].[Cargo] CHECK CONSTRAINT [CK_Cargo_Importe]
GO

ALTER TABLE [dbo].[AntecedentePaciente]  WITH CHECK ADD  CONSTRAINT [CK_Antecedente_Baja] CHECK  (([FechaBaja] IS NULL AND [IdUsuarioBaja] IS NULL OR [FechaBaja] IS NOT NULL AND [IdUsuarioBaja] IS NOT NULL))
GO

ALTER TABLE [dbo].[AntecedentePaciente] CHECK CONSTRAINT [CK_Antecedente_Baja]
GO

ALTER TABLE [dbo].[AntecedentePaciente]  WITH CHECK ADD  CONSTRAINT [CK_Antecedente_Tipo] CHECK  (([Tipo]='Observacion' OR [Tipo]='Medicacion' OR [Tipo]='Enfermedad' OR [Tipo]='Alergia'))
GO

ALTER TABLE [dbo].[AntecedentePaciente] CHECK CONSTRAINT [CK_Antecedente_Tipo]
GO

ALTER TABLE [dbo].[Paciente]  WITH CHECK ADD  CONSTRAINT [CK_Paciente_PlanConObra] CHECK  (([IdPlan] IS NULL OR [IdObraSocial] IS NOT NULL))
GO

ALTER TABLE [dbo].[Paciente] CHECK CONSTRAINT [CK_Paciente_PlanConObra]
GO

ALTER TABLE [dbo].[CuestionarioMedico]  WITH CHECK ADD  CONSTRAINT [CK_Cuestionario_RespuestasJson] CHECK  ((isjson([Respuestas])=(1)))
GO

ALTER TABLE [dbo].[CuestionarioMedico] CHECK CONSTRAINT [CK_Cuestionario_RespuestasJson]
GO

SET ANSI_NULLS ON
GO

SET QUOTED_IDENTIFIER ON
GO


------------------------------------------------------------------
-- Rol de la odontóloga: también cuentan sus consultas
------------------------------------------------------------------
CREATE   TRIGGER TR_Usuario_ProtegerRolOdontologa
ON Usuario
AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    IF NOT UPDATE(Rol)
        RETURN;

    IF EXISTS (
        SELECT 1
        FROM inserted i
        INNER JOIN deleted d ON d.IdUsuario = i.IdUsuario
        WHERE d.Rol = 'Odontologa'
          AND i.Rol <> 'Odontologa'
          AND (
              EXISTS (SELECT 1 FROM Turno t WHERE t.IdOdontologa = i.IdUsuario)
              OR EXISTS (SELECT 1 FROM Turno t WHERE t.IdUsuarioConfirmaConsulta = i.IdUsuario)
              OR EXISTS (SELECT 1 FROM Disponibilidad x WHERE x.IdOdontologa = i.IdUsuario)
              OR EXISTS (SELECT 1 FROM Consulta c WHERE c.IdOdontologa = i.IdUsuario)
          )
    )
    BEGIN
        THROW 50014,
            'No se puede cambiar el rol de una odontologa que tiene turnos, disponibilidad, consultas o atenciones confirmadas.',
            1;
    END;
END;
GO

ALTER TABLE [dbo].[Usuario] ENABLE TRIGGER [TR_Usuario_ProtegerRolOdontologa]
GO

SET ANSI_NULLS ON
GO

SET QUOTED_IDENTIFIER ON
GO

CREATE TRIGGER TR_Procedimiento_ProtegerHistoria
ON Procedimiento
AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;

    IF EXISTS (
        SELECT 1
        FROM (SELECT IdConsulta FROM inserted UNION SELECT IdConsulta FROM deleted) p
        INNER JOIN Consulta c ON c.IdConsulta = p.IdConsulta
        WHERE CAST(c.FechaHoraRegistro AS DATE) < CAST(SYSDATETIME() AS DATE)
    )
    BEGIN
        THROW 50024,
            'La consulta es de un día anterior: sus trabajos no se modifican. Agregue una aclaración.',
            1;
    END;
END;
GO

ALTER TABLE [dbo].[Procedimiento] ENABLE TRIGGER [TR_Procedimiento_ProtegerHistoria]
GO

SET ANSI_NULLS ON
GO

SET QUOTED_IDENTIFIER ON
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

ALTER TABLE [dbo].[PagoCargo] ENABLE TRIGGER [TR_PagoCargo_Auditar]
GO

SET ANSI_NULLS ON
GO

SET QUOTED_IDENTIFIER ON
GO

CREATE TRIGGER TR_PagoCargo_ValidarAplicacion
ON PagoCargo
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    -- El pago y el cargo deben pertenecer al mismo paciente.
    IF EXISTS (
        SELECT 1
        FROM inserted i
        INNER JOIN Pago p ON p.IdPago = i.IdPago
        INNER JOIN Cargo c ON c.IdCargo = i.IdCargo
        WHERE p.IdPaciente <> c.IdPaciente
    )
    BEGIN
        THROW 50001,
            'El pago y el cargo deben pertenecer al mismo paciente.',
            1;
    END;

    -- No se permiten aplicaciones a cargos anulados.
    IF EXISTS (
        SELECT 1
        FROM inserted i
        INNER JOIN Cargo c ON c.IdCargo = i.IdCargo
        WHERE c.Estado = 'Anulado'
    )
    BEGIN
        THROW 50009,
            'No se puede aplicar un pago a un cargo anulado.',
            1;
    END;

    -- Ni de pagos anulados.
    IF EXISTS (
        SELECT 1
        FROM inserted i
        INNER JOIN Pago p ON p.IdPago = i.IdPago
        WHERE p.Estado = 'Anulado'
    )
    BEGIN
        THROW 50020,
            'No se puede aplicar un pago anulado.',
            1;
    END;

    -- Lo aplicado a un pago no puede superar lo recibido.
    IF EXISTS (
        SELECT 1
        FROM Pago p
        INNER JOIN (
            SELECT IdPago, SUM(ImporteAplicado) AS TotalAplicado
            FROM PagoCargo
            GROUP BY IdPago
        ) a ON a.IdPago = p.IdPago
        WHERE a.TotalAplicado > p.Importe
    )
    BEGIN
        THROW 50002,
            'El importe aplicado supera el importe del pago.',
            1;
    END;

    -- Lo aplicado a un cargo activo no puede superar su importe.
    IF EXISTS (
        SELECT 1
        FROM Cargo c
        INNER JOIN (
            SELECT IdCargo, SUM(ImporteAplicado) AS TotalAplicado
            FROM PagoCargo
            GROUP BY IdCargo
        ) a ON a.IdCargo = c.IdCargo
        WHERE a.TotalAplicado > c.Importe
          AND c.Estado = 'Activo'
    )
    BEGIN
        THROW 50003,
            'El importe aplicado supera el importe del cargo.',
            1;
    END;
END;
GO

ALTER TABLE [dbo].[PagoCargo] ENABLE TRIGGER [TR_PagoCargo_ValidarAplicacion]
GO

SET ANSI_NULLS ON
GO

SET QUOTED_IDENTIFIER ON
GO


CREATE TRIGGER TR_Disponibilidad_DetectarConflictos
ON Disponibilidad
AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;

    -- Se recalculan los turnos futuros reservados de las odontólogas afectadas.
    -- Los turnos pasados no se tocan: borrar disponibilidades viejas no debe
    -- generar avisos.
    WITH Recalculo AS (
        SELECT
            t.IdTurno,
            CASE
                WHEN NOT EXISTS (
                         -- Sigue dentro de una disponibilidad habilitada...
                         SELECT 1
                         FROM Disponibilidad d
                         WHERE d.IdOdontologa = t.IdOdontologa
                           AND d.Estado = 'Disponible'
                           AND t.FechaHoraInicio >= d.FechaHoraInicio
                           AND t.FechaHoraFin <= d.FechaHoraFin
                     )
                  OR EXISTS (
                         -- ...y no se cruza con un horario bloqueado.
                         SELECT 1
                         FROM Disponibilidad b
                         WHERE b.IdOdontologa = t.IdOdontologa
                           AND b.Estado = 'Bloqueada'
                           AND b.FechaHoraInicio < t.FechaHoraFin
                           AND b.FechaHoraFin > t.FechaHoraInicio
                     )
                THEN CAST(1 AS BIT)
                ELSE CAST(0 AS BIT)
            END AS EnConflicto
        FROM Turno t
        WHERE t.EstadoTurno = 'Reservado'
          AND t.FechaHoraFin > SYSDATETIME()
          AND t.IdOdontologa IN (
              SELECT IdOdontologa FROM inserted
              UNION
              SELECT IdOdontologa FROM deleted
          )
    )
    -- Solo se actualizan los turnos cuya marca cambia. Esto dispara los
    -- triggers de Turno: historial y notificación.
    UPDATE t
    SET TieneConflictoHorario = r.EnConflicto
    FROM Turno t
    INNER JOIN Recalculo r ON r.IdTurno = t.IdTurno
    WHERE t.TieneConflictoHorario <> r.EnConflicto;
END;
GO

ALTER TABLE [dbo].[Disponibilidad] ENABLE TRIGGER [TR_Disponibilidad_DetectarConflictos]
GO

SET ANSI_NULLS ON
GO

SET QUOTED_IDENTIFIER ON
GO


------------------------------------------------------------------
-- 1. Roles en Disponibilidad
------------------------------------------------------------------
CREATE TRIGGER TR_Disponibilidad_ValidarOdontologa
ON Disponibilidad
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    IF EXISTS (
        SELECT 1
        FROM inserted i
        INNER JOIN Usuario u ON u.IdUsuario = i.IdOdontologa
        WHERE u.Rol <> 'Odontologa'
    )
    BEGIN
        THROW 50011,
            'Los turnos y la disponibilidad solo se asignan a usuarios con rol Odontologa.',
            1;
    END;
END;
GO

ALTER TABLE [dbo].[Disponibilidad] ENABLE TRIGGER [TR_Disponibilidad_ValidarOdontologa]
GO

EXEC sp_settriggerorder @triggername=N'[dbo].[TR_Disponibilidad_ValidarOdontologa]', @order=N'First', @stmttype=N'INSERT'
GO

EXEC sp_settriggerorder @triggername=N'[dbo].[TR_Disponibilidad_ValidarOdontologa]', @order=N'First', @stmttype=N'UPDATE'
GO

SET ANSI_NULLS ON
GO

SET QUOTED_IDENTIFIER ON
GO


CREATE   TRIGGER TR_Turno_EvitarSuperposicion
ON Turno
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    -- Solo chocan dos turnos comunes. Un sobreturno puede compartir horario.
    IF EXISTS (
        SELECT 1
        FROM inserted i
        INNER JOIN Turno t
            ON t.IdOdontologa = i.IdOdontologa
            AND t.IdTurno <> i.IdTurno
            AND t.EstadoTurno = 'Reservado'
            AND i.EstadoTurno = 'Reservado'
            AND t.EsSobreturno = 0
            AND i.EsSobreturno = 0
            AND i.FechaHoraInicio < t.FechaHoraFin
            AND i.FechaHoraFin > t.FechaHoraInicio
    )
    BEGIN
        THROW 50004,
            'La odontologa ya tiene un turno reservado en ese horario. Si es un sobreturno, hay que marcarlo como tal.',
            1;
    END;
END;
GO

ALTER TABLE [dbo].[Turno] ENABLE TRIGGER [TR_Turno_EvitarSuperposicion]
GO

SET ANSI_NULLS ON
GO

SET QUOTED_IDENTIFIER ON
GO


------------------------------------------------------------------
-- 4. Turno: avisar cuando aparece o se resuelve un conflicto
------------------------------------------------------------------
CREATE TRIGGER TR_Turno_NotificarConflicto
ON Turno
AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    IF NOT UPDATE(TieneConflictoHorario)
        RETURN;

    -- Conflicto nuevo: aviso a recepción, que es quien reprograma.
    INSERT INTO Notificacion (IdTurno, RolDestino, Tipo, Mensaje)
    SELECT
        i.IdTurno,
        'Recepcionista',
        'ConflictoHorario',
        CONCAT(
            N'El turno de ', p.Nombre, N' ', p.Apellido,
            N' del ', FORMAT(i.FechaHoraInicio, 'dd/MM/yyyy HH:mm'),
            N' quedó fuera de la disponibilidad de la odontóloga. Hay que reprogramarlo o cancelarlo.'
        )
    FROM inserted i
    INNER JOIN deleted d ON d.IdTurno = i.IdTurno
    INNER JOIN Paciente p ON p.IdPaciente = i.IdPaciente
    WHERE i.TieneConflictoHorario = 1
      AND d.TieneConflictoHorario = 0;

    -- Conflicto resuelto (reprogramado, cancelado o la disponibilidad volvió):
    -- se cierran sus avisos abiertos.
    UPDATE n
    SET Estado = 'Resuelta',
        FechaRevision = SYSDATETIME()
    FROM Notificacion n
    INNER JOIN inserted i ON i.IdTurno = n.IdTurno
    INNER JOIN deleted d ON d.IdTurno = i.IdTurno
    WHERE n.Tipo = 'ConflictoHorario'
      AND n.Estado <> 'Resuelta'
      AND i.TieneConflictoHorario = 0
      AND d.TieneConflictoHorario = 1;
END;
GO

ALTER TABLE [dbo].[Turno] ENABLE TRIGGER [TR_Turno_NotificarConflicto]
GO

SET ANSI_NULLS ON
GO

SET QUOTED_IDENTIFIER ON
GO


------------------------------------------------------------------
-- 5. Historial: registrar la aparición y resolución de conflictos
------------------------------------------------------------------
CREATE   TRIGGER TR_Turno_RegistrarHistorial
ON Turno
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @IdUsuarioActual INT =
        TRY_CAST(SESSION_CONTEXT(N'IdUsuario') AS INT);

    IF @IdUsuarioActual IS NULL
    BEGIN
        THROW 50007,
            'No se puede registrar el turno sin identificar al usuario.',
            1;
    END;

    -- Exigir motivo al crear un turno cancelado
    -- o al cambiarlo a Cancelado
    IF EXISTS (
        SELECT 1
        FROM inserted i
        LEFT JOIN deleted d
            ON d.IdTurno = i.IdTurno
        WHERE i.EstadoTurno = 'Cancelado'
          AND (
              d.IdTurno IS NULL
              OR d.EstadoTurno <> 'Cancelado'
          )
          AND (
              i.MotivoCancelacion IS NULL
              OR LTRIM(RTRIM(i.MotivoCancelacion)) = ''
          )
    )
    BEGIN
        THROW 50008,
            'Debe indicar el motivo de la cancelacion del turno.',
            1;
    END;

    -- Registrar creación y modificaciones
    INSERT INTO HistorialTurno (
        IdTurno,
        IdUsuario,
        TipoCambio,
        EstadoAnterior,
        EstadoNuevo,
        FechaHoraInicioAnterior,
        FechaHoraFinAnterior,
        FechaHoraInicioNueva,
        FechaHoraFinNueva,
        Observaciones
    )
    SELECT
        i.IdTurno,
        @IdUsuarioActual,
        CASE
            WHEN d.IdTurno IS NULL
                THEN 'Creacion'
            WHEN d.EstadoTurno <> i.EstadoTurno
                THEN 'Cambio de estado'
            WHEN d.FechaHoraInicio <> i.FechaHoraInicio
              OR d.FechaHoraFin <> i.FechaHoraFin
                THEN 'Cambio de horario'
            WHEN d.TieneConflictoHorario = 0 AND i.TieneConflictoHorario = 1
                THEN 'Conflicto detectado'
            WHEN d.TieneConflictoHorario = 1 AND i.TieneConflictoHorario = 0
                THEN 'Conflicto resuelto'
            ELSE 'Modificacion'
        END,
        d.EstadoTurno,
        i.EstadoTurno,
        d.FechaHoraInicio,
        d.FechaHoraFin,
        i.FechaHoraInicio,
        i.FechaHoraFin,
        CASE
            WHEN i.EstadoTurno = 'Cancelado'
             AND (
                 d.IdTurno IS NULL
                 OR d.EstadoTurno <> 'Cancelado'
             )
                THEN i.MotivoCancelacion
            ELSE i.Observaciones
        END
    FROM inserted i
    LEFT JOIN deleted d
        ON d.IdTurno = i.IdTurno;
END;
GO

ALTER TABLE [dbo].[Turno] ENABLE TRIGGER [TR_Turno_RegistrarHistorial]
GO

SET ANSI_NULLS ON
GO

SET QUOTED_IDENTIFIER ON
GO


------------------------------------------------------------------
-- 2. Sin turnos nuevos con deuda vencida
------------------------------------------------------------------
CREATE TRIGGER TR_Turno_ValidarDeuda
ON Turno
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    IF EXISTS (
        SELECT 1
        FROM inserted i
        LEFT JOIN deleted d ON d.IdTurno = i.IdTurno
        INNER JOIN vw_AlertaDeuda a ON a.IdPaciente = i.IdPaciente
        WHERE i.EstadoTurno = 'Reservado'
          AND (
              d.IdTurno IS NULL                   -- turno nuevo
              OR d.EstadoTurno <> 'Reservado'     -- turno cancelado que se reactiva
              OR d.IdPaciente <> i.IdPaciente     -- turno que pasa a otro paciente
          )
    )
    BEGIN
        THROW 50019,
            'El paciente tiene una deuda vencida. No se le puede dar un turno hasta que la cancele.',
            1;
    END;
END;
GO

ALTER TABLE [dbo].[Turno] ENABLE TRIGGER [TR_Turno_ValidarDeuda]
GO

SET ANSI_NULLS ON
GO

SET QUOTED_IDENTIFIER ON
GO


------------------------------------------------------------------
-- 3. Turno: validar solo cambios de horario y apagar la marca
------------------------------------------------------------------
CREATE   TRIGGER TR_Turno_ValidarDisponibilidad
ON Turno
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    -- Turnos que hay que validar: nuevos, reprogramados, cambiados de
    -- odontóloga o reactivados. Registrar la llegada, confirmar la atención
    -- o marcar un conflicto no vuelve a validar el horario.
    DECLARE @AValidar TABLE (IdTurno INT PRIMARY KEY);

    INSERT INTO @AValidar (IdTurno)
    SELECT i.IdTurno
    FROM inserted i
    LEFT JOIN deleted d ON d.IdTurno = i.IdTurno
    WHERE i.EstadoTurno = 'Reservado'
      AND (
          d.IdTurno IS NULL
          OR d.EstadoTurno <> 'Reservado'
          OR d.IdOdontologa <> i.IdOdontologa
          OR d.FechaHoraInicio <> i.FechaHoraInicio
          OR d.FechaHoraFin <> i.FechaHoraFin
      );

    IF EXISTS (
        SELECT 1
        FROM inserted i
        INNER JOIN @AValidar v ON v.IdTurno = i.IdTurno
        WHERE NOT EXISTS (
              SELECT 1
              FROM Disponibilidad d
              WHERE d.IdOdontologa = i.IdOdontologa
                AND d.Estado = 'Disponible'
                AND i.FechaHoraInicio >= d.FechaHoraInicio
                AND i.FechaHoraFin <= d.FechaHoraFin
                AND NOT EXISTS (
                    SELECT 1
                    FROM Disponibilidad b
                    WHERE b.IdOdontologa = i.IdOdontologa
                      AND b.Estado = 'Bloqueada'
                      AND b.FechaHoraInicio < i.FechaHoraFin
                      AND b.FechaHoraFin > i.FechaHoraInicio
                )
          )
    )
    BEGIN
        THROW 50005,
            'El turno no esta dentro de una disponibilidad habilitada.',
            1;
    END;

    -- Un turno que acaba de pasar la validación, o que se canceló,
    -- ya no está en conflicto.
    UPDATE t
    SET TieneConflictoHorario = 0
    FROM Turno t
    WHERE t.TieneConflictoHorario = 1
      AND (
          t.IdTurno IN (SELECT IdTurno FROM @AValidar)
          OR t.IdTurno IN (SELECT IdTurno FROM inserted WHERE EstadoTurno = 'Cancelado')
      );
END;
GO

ALTER TABLE [dbo].[Turno] ENABLE TRIGGER [TR_Turno_ValidarDisponibilidad]
GO

SET ANSI_NULLS ON
GO

SET QUOTED_IDENTIFIER ON
GO


------------------------------------------------------------------
-- 3. Cualquiera de las dos confirma la atención
------------------------------------------------------------------
CREATE   TRIGGER TR_Turno_ValidarRoles
ON Turno
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    -- Solo se revisan las filas donde cambió la persona asignada.
    -- (Desde la migración 08, la atención la puede confirmar cualquier usuario.)
    IF EXISTS (
        SELECT 1
        FROM inserted i
        LEFT JOIN deleted d ON d.IdTurno = i.IdTurno
        INNER JOIN Usuario u ON u.IdUsuario = i.IdOdontologa
        WHERE (d.IdTurno IS NULL OR d.IdOdontologa <> i.IdOdontologa)
          AND u.Rol <> 'Odontologa'
    )
    BEGIN
        THROW 50011,
            'Los turnos y la disponibilidad solo se asignan a usuarios con rol Odontologa.',
            1;
    END;
END;
GO

ALTER TABLE [dbo].[Turno] ENABLE TRIGGER [TR_Turno_ValidarRoles]
GO

EXEC sp_settriggerorder @triggername=N'[dbo].[TR_Turno_ValidarRoles]', @order=N'First', @stmttype=N'INSERT'
GO

EXEC sp_settriggerorder @triggername=N'[dbo].[TR_Turno_ValidarRoles]', @order=N'First', @stmttype=N'UPDATE'
GO

SET ANSI_NULLS ON
GO

SET QUOTED_IDENTIFIER ON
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

ALTER TABLE [dbo].[Pago] ENABLE TRIGGER [TR_Pago_Auditar]
GO

SET ANSI_NULLS ON
GO

SET QUOTED_IDENTIFIER ON
GO

CREATE TRIGGER TR_Pago_ProtegerAplicaciones
ON Pago
AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    IF NOT (UPDATE(IdPaciente) OR UPDATE(Importe) OR UPDATE(Estado))
        RETURN;

    -- No se anula un pago que está aplicado a cargos.
    IF EXISTS (
        SELECT 1
        FROM inserted i
        WHERE i.Estado = 'Anulado'
          AND EXISTS (SELECT 1 FROM PagoCargo pc WHERE pc.IdPago = i.IdPago)
    )
    BEGIN
        THROW 50021,
            'No se puede anular un pago aplicado a cargos. Desaplíquelo primero.',
            1;
    END;

    -- Un pago anulado no vuelve a estar activo.
    IF EXISTS (
        SELECT 1
        FROM inserted i
        INNER JOIN deleted d ON d.IdPago = i.IdPago
        WHERE d.Estado = 'Anulado' AND i.Estado = 'Activo'
    )
    BEGIN
        THROW 50022,
            'Un pago anulado no se reactiva. Cargue un pago nuevo.',
            1;
    END;

    -- El pago y los cargos a los que se aplicó siguen siendo del mismo paciente.
    IF EXISTS (
        SELECT 1
        FROM inserted i
        INNER JOIN PagoCargo pc ON pc.IdPago = i.IdPago
        INNER JOIN Cargo c ON c.IdCargo = pc.IdCargo
        WHERE c.IdPaciente <> i.IdPaciente
    )
    BEGIN
        THROW 50001,
            'El pago y el cargo deben pertenecer al mismo paciente.',
            1;
    END;

    -- El pago no puede quedar valiendo menos de lo que ya se aplicó.
    IF EXISTS (
        SELECT 1
        FROM inserted i
        INNER JOIN (
            SELECT IdPago, SUM(ImporteAplicado) AS TotalAplicado
            FROM PagoCargo
            GROUP BY IdPago
        ) a ON a.IdPago = i.IdPago
        WHERE a.TotalAplicado > i.Importe
    )
    BEGIN
        THROW 50002,
            'El importe aplicado supera el importe del pago.',
            1;
    END;
END;
GO

ALTER TABLE [dbo].[Pago] ENABLE TRIGGER [TR_Pago_ProtegerAplicaciones]
GO

SET ANSI_NULLS ON
GO

SET QUOTED_IDENTIFIER ON
GO

CREATE TRIGGER TR_Consulta_ProtegerHistoria
ON Consulta
AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    -- EXCEPT compara NULL con NULL como iguales: solo cuenta lo que cambió de verdad.
    IF EXISTS (
        SELECT 1
        FROM inserted i
        INNER JOIN deleted d ON d.IdConsulta = i.IdConsulta
        WHERE CAST(d.FechaHoraRegistro AS DATE) < CAST(SYSDATETIME() AS DATE)
          AND EXISTS (
              SELECT i.IdPaciente, i.FechaHoraConsulta, i.Motivo, i.Observaciones, i.EvolucionClinica,
                     i.FechaProximoControl, i.ObservacionesProximoControl, i.IdOdontologa, i.IdTurno,
                     i.IdUsuarioRegistro, i.FechaHoraRegistro
              EXCEPT
              SELECT d.IdPaciente, d.FechaHoraConsulta, d.Motivo, d.Observaciones, d.EvolucionClinica,
                     d.FechaProximoControl, d.ObservacionesProximoControl, d.IdOdontologa, d.IdTurno,
                     d.IdUsuarioRegistro, d.FechaHoraRegistro)
    )
    BEGIN
        THROW 50023,
            'La consulta es de un día anterior: no se modifica. Agregue una aclaración.',
            1;
    END;
END;
GO

ALTER TABLE [dbo].[Consulta] ENABLE TRIGGER [TR_Consulta_ProtegerHistoria]
GO

SET ANSI_NULLS ON
GO

SET QUOTED_IDENTIFIER ON
GO


------------------------------------------------------------------
-- 1. Reglas de la consulta que no se pueden escribir como FK
------------------------------------------------------------------
CREATE TRIGGER TR_Consulta_Validar
ON Consulta
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    IF EXISTS (
        SELECT 1
        FROM inserted i
        INNER JOIN Usuario u ON u.IdUsuario = i.IdOdontologa
        WHERE u.Rol <> 'Odontologa'
    )
    BEGIN
        THROW 50016,
            'La odontologa responsable de la consulta debe tener rol Odontologa.',
            1;
    END;

    -- Solo se revisa cuando se vincula (o cambia) el turno, para no trabar
    -- la edición de una consulta vieja cuyo turno se canceló después.
    IF EXISTS (
        SELECT 1
        FROM inserted i
        LEFT JOIN deleted d ON d.IdConsulta = i.IdConsulta
        INNER JOIN Turno t ON t.IdTurno = i.IdTurno
        WHERE t.EstadoTurno = 'Cancelado'
          AND (d.IdConsulta IS NULL OR d.IdTurno IS NULL OR d.IdTurno <> i.IdTurno)
    )
    BEGIN
        THROW 50017,
            'No se puede registrar una consulta sobre un turno cancelado.',
            1;
    END;
END;
GO

ALTER TABLE [dbo].[Consulta] ENABLE TRIGGER [TR_Consulta_Validar]
GO

SET ANSI_NULLS ON
GO

SET QUOTED_IDENTIFIER ON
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

ALTER TABLE [dbo].[Cargo] ENABLE TRIGGER [TR_Cargo_Auditar]
GO

SET ANSI_NULLS ON
GO

SET QUOTED_IDENTIFIER ON
GO


------------------------------------------------------------------
-- 1. Cargo
------------------------------------------------------------------
CREATE TRIGGER TR_Cargo_ProtegerPagosAplicados
ON Cargo
AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    -- Lo único que puede romper una aplicación existente es cambiar
    -- el paciente, el importe o el estado del cargo.
    IF NOT (UPDATE(IdPaciente) OR UPDATE(Importe) OR UPDATE(Estado))
        RETURN;

    -- No se anula un cargo que tiene pagos aplicados.
    IF EXISTS (
        SELECT 1
        FROM inserted i
        WHERE i.Estado = 'Anulado'
          AND EXISTS (SELECT 1 FROM PagoCargo pc WHERE pc.IdCargo = i.IdCargo)
    )
    BEGIN
        THROW 50010,
            'No se puede anular un cargo con pagos aplicados. Desaplique los pagos primero.',
            1;
    END;

    -- El cargo y sus pagos siguen siendo del mismo paciente.
    IF EXISTS (
        SELECT 1
        FROM inserted i
        INNER JOIN PagoCargo pc ON pc.IdCargo = i.IdCargo
        INNER JOIN Pago p ON p.IdPago = pc.IdPago
        WHERE p.IdPaciente <> i.IdPaciente
    )
    BEGIN
        THROW 50001,
            'El pago y el cargo deben pertenecer al mismo paciente.',
            1;
    END;

    -- El cargo no puede quedar valiendo menos de lo que ya se pagó.
    IF EXISTS (
        SELECT 1
        FROM inserted i
        INNER JOIN (
            SELECT IdCargo, SUM(ImporteAplicado) AS TotalAplicado
            FROM PagoCargo
            GROUP BY IdCargo
        ) a ON a.IdCargo = i.IdCargo
        WHERE a.TotalAplicado > i.Importe
    )
    BEGIN
        THROW 50003,
            'El importe aplicado supera el importe del cargo.',
            1;
    END;
END;
GO

ALTER TABLE [dbo].[Cargo] ENABLE TRIGGER [TR_Cargo_ProtegerPagosAplicados]
GO

SET ANSI_NULLS ON
GO

SET QUOTED_IDENTIFIER ON
GO


------------------------------------------------------------------
-- 3. Cuestionario médico: las versiones no se tocan
------------------------------------------------------------------
CREATE TRIGGER TR_CuestionarioMedico_ProtegerVersiones
ON CuestionarioMedico
AFTER UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;

    -- DELETE: hay filas en deleted y ninguna en inserted.
    IF NOT EXISTS (SELECT 1 FROM inserted)
    BEGIN
        THROW 50018,
            'Los cuestionarios medicos no se modifican ni se borran. Cargue una version nueva.',
            1;
    END;

    -- UPDATE: solo se permite completar la firma si todavía no estaba.
    -- EXCEPT compara también los NULL como iguales, así que detecta
    -- cualquier diferencia en las columnas protegidas.
    IF EXISTS (
        SELECT d.IdCuestionario, d.IdPaciente, d.IdVersionFormulario, d.FechaCompletado,
               d.Respuestas, d.Aclaracion, d.DNIConfirmacion
        FROM deleted d
        EXCEPT
        SELECT i.IdCuestionario, i.IdPaciente, i.IdVersionFormulario, i.FechaCompletado,
               i.Respuestas, i.Aclaracion, i.DNIConfirmacion
        FROM inserted i
    )
    OR EXISTS (
        SELECT 1
        FROM inserted i
        INNER JOIN deleted d ON d.IdCuestionario = i.IdCuestionario
        WHERE (d.FechaFirma IS NOT NULL
               AND (i.FechaFirma IS NULL OR i.FechaFirma <> d.FechaFirma))
           OR (d.RutaFirma IS NOT NULL
               AND (i.RutaFirma IS NULL OR i.RutaFirma <> d.RutaFirma))
    )
    BEGIN
        THROW 50018,
            'Los cuestionarios medicos no se modifican ni se borran. Cargue una version nueva.',
            1;
    END;
END;
GO

ALTER TABLE [dbo].[CuestionarioMedico] ENABLE TRIGGER [TR_CuestionarioMedico_ProtegerVersiones]
GO

SET ANSI_NULLS ON
GO

SET QUOTED_IDENTIFIER ON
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
  AND pg.NumeroFactura IS NULL
  AND pg.Estado = 'Activo';
GO

SET ANSI_NULLS ON
GO

SET QUOTED_IDENTIFIER ON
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

SET ANSI_NULLS ON
GO

SET QUOTED_IDENTIFIER ON
GO


CREATE   PROCEDURE usp_CrearTurno
    @IdPaciente      INT,
    @IdOdontologa    INT,
    @FechaHoraInicio DATETIME2,
    @DuracionMinutos INT = 30,
    @Observaciones   NVARCHAR(1000) = NULL,
    @IdTurno         INT = NULL OUTPUT,
    @EsSobreturno    BIT = 0
AS
BEGIN
    SET NOCOUNT ON;

    IF @DuracionMinutos IS NULL OR @DuracionMinutos <= 0
    BEGIN
        THROW 50015,
            'La duracion del turno debe ser mayor a cero minutos.',
            1;
    END;

    -- Superposición, disponibilidad, deuda, roles e historial los controlan
    -- los triggers de Turno.
    INSERT INTO Turno (IdPaciente, IdOdontologa, FechaHoraInicio, FechaHoraFin, Observaciones, EsSobreturno)
    VALUES (
        @IdPaciente,
        @IdOdontologa,
        @FechaHoraInicio,
        DATEADD(MINUTE, @DuracionMinutos, @FechaHoraInicio),
        @Observaciones,
        ISNULL(@EsSobreturno, 0)
    );

    SET @IdTurno = SCOPE_IDENTITY();
END;
GO

-- Datos de referencia: VersionFormularioMedico
SET IDENTITY_INSERT [dbo].[VersionFormularioMedico] ON
INSERT [dbo].[VersionFormularioMedico] ([IdVersionFormulario], [NumeroVersion], [FechaCreacion], [RutaArchivo], [Estado], [Definicion]) VALUES (21, 1, CAST(N'2026-12-02T23:33:12.1589541' AS DateTime2), N'formularios/cuestionario_medico_v1.pdf', N'Vigente', N'{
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
}')
SET IDENTITY_INSERT [dbo].[VersionFormularioMedico] OFF
GO

-- Datos de referencia: PiezaDental
INSERT [dbo].[PiezaDental] ([NumeroPieza], [Denticion], [Cuadrante]) VALUES (11, N'Permanente', 1)
INSERT [dbo].[PiezaDental] ([NumeroPieza], [Denticion], [Cuadrante]) VALUES (12, N'Permanente', 1)
INSERT [dbo].[PiezaDental] ([NumeroPieza], [Denticion], [Cuadrante]) VALUES (13, N'Permanente', 1)
INSERT [dbo].[PiezaDental] ([NumeroPieza], [Denticion], [Cuadrante]) VALUES (14, N'Permanente', 1)
INSERT [dbo].[PiezaDental] ([NumeroPieza], [Denticion], [Cuadrante]) VALUES (15, N'Permanente', 1)
INSERT [dbo].[PiezaDental] ([NumeroPieza], [Denticion], [Cuadrante]) VALUES (16, N'Permanente', 1)
INSERT [dbo].[PiezaDental] ([NumeroPieza], [Denticion], [Cuadrante]) VALUES (17, N'Permanente', 1)
INSERT [dbo].[PiezaDental] ([NumeroPieza], [Denticion], [Cuadrante]) VALUES (18, N'Permanente', 1)
INSERT [dbo].[PiezaDental] ([NumeroPieza], [Denticion], [Cuadrante]) VALUES (21, N'Permanente', 2)
INSERT [dbo].[PiezaDental] ([NumeroPieza], [Denticion], [Cuadrante]) VALUES (22, N'Permanente', 2)
INSERT [dbo].[PiezaDental] ([NumeroPieza], [Denticion], [Cuadrante]) VALUES (23, N'Permanente', 2)
INSERT [dbo].[PiezaDental] ([NumeroPieza], [Denticion], [Cuadrante]) VALUES (24, N'Permanente', 2)
INSERT [dbo].[PiezaDental] ([NumeroPieza], [Denticion], [Cuadrante]) VALUES (25, N'Permanente', 2)
INSERT [dbo].[PiezaDental] ([NumeroPieza], [Denticion], [Cuadrante]) VALUES (26, N'Permanente', 2)
INSERT [dbo].[PiezaDental] ([NumeroPieza], [Denticion], [Cuadrante]) VALUES (27, N'Permanente', 2)
INSERT [dbo].[PiezaDental] ([NumeroPieza], [Denticion], [Cuadrante]) VALUES (28, N'Permanente', 2)
INSERT [dbo].[PiezaDental] ([NumeroPieza], [Denticion], [Cuadrante]) VALUES (31, N'Permanente', 3)
INSERT [dbo].[PiezaDental] ([NumeroPieza], [Denticion], [Cuadrante]) VALUES (32, N'Permanente', 3)
INSERT [dbo].[PiezaDental] ([NumeroPieza], [Denticion], [Cuadrante]) VALUES (33, N'Permanente', 3)
INSERT [dbo].[PiezaDental] ([NumeroPieza], [Denticion], [Cuadrante]) VALUES (34, N'Permanente', 3)
INSERT [dbo].[PiezaDental] ([NumeroPieza], [Denticion], [Cuadrante]) VALUES (35, N'Permanente', 3)
INSERT [dbo].[PiezaDental] ([NumeroPieza], [Denticion], [Cuadrante]) VALUES (36, N'Permanente', 3)
INSERT [dbo].[PiezaDental] ([NumeroPieza], [Denticion], [Cuadrante]) VALUES (37, N'Permanente', 3)
INSERT [dbo].[PiezaDental] ([NumeroPieza], [Denticion], [Cuadrante]) VALUES (38, N'Permanente', 3)
INSERT [dbo].[PiezaDental] ([NumeroPieza], [Denticion], [Cuadrante]) VALUES (41, N'Permanente', 4)
INSERT [dbo].[PiezaDental] ([NumeroPieza], [Denticion], [Cuadrante]) VALUES (42, N'Permanente', 4)
INSERT [dbo].[PiezaDental] ([NumeroPieza], [Denticion], [Cuadrante]) VALUES (43, N'Permanente', 4)
INSERT [dbo].[PiezaDental] ([NumeroPieza], [Denticion], [Cuadrante]) VALUES (44, N'Permanente', 4)
INSERT [dbo].[PiezaDental] ([NumeroPieza], [Denticion], [Cuadrante]) VALUES (45, N'Permanente', 4)
INSERT [dbo].[PiezaDental] ([NumeroPieza], [Denticion], [Cuadrante]) VALUES (46, N'Permanente', 4)
INSERT [dbo].[PiezaDental] ([NumeroPieza], [Denticion], [Cuadrante]) VALUES (47, N'Permanente', 4)
INSERT [dbo].[PiezaDental] ([NumeroPieza], [Denticion], [Cuadrante]) VALUES (48, N'Permanente', 4)
INSERT [dbo].[PiezaDental] ([NumeroPieza], [Denticion], [Cuadrante]) VALUES (51, N'Temporal', 5)
INSERT [dbo].[PiezaDental] ([NumeroPieza], [Denticion], [Cuadrante]) VALUES (52, N'Temporal', 5)
INSERT [dbo].[PiezaDental] ([NumeroPieza], [Denticion], [Cuadrante]) VALUES (53, N'Temporal', 5)
INSERT [dbo].[PiezaDental] ([NumeroPieza], [Denticion], [Cuadrante]) VALUES (54, N'Temporal', 5)
INSERT [dbo].[PiezaDental] ([NumeroPieza], [Denticion], [Cuadrante]) VALUES (55, N'Temporal', 5)
INSERT [dbo].[PiezaDental] ([NumeroPieza], [Denticion], [Cuadrante]) VALUES (61, N'Temporal', 6)
INSERT [dbo].[PiezaDental] ([NumeroPieza], [Denticion], [Cuadrante]) VALUES (62, N'Temporal', 6)
INSERT [dbo].[PiezaDental] ([NumeroPieza], [Denticion], [Cuadrante]) VALUES (63, N'Temporal', 6)
INSERT [dbo].[PiezaDental] ([NumeroPieza], [Denticion], [Cuadrante]) VALUES (64, N'Temporal', 6)
INSERT [dbo].[PiezaDental] ([NumeroPieza], [Denticion], [Cuadrante]) VALUES (65, N'Temporal', 6)
INSERT [dbo].[PiezaDental] ([NumeroPieza], [Denticion], [Cuadrante]) VALUES (71, N'Temporal', 7)
INSERT [dbo].[PiezaDental] ([NumeroPieza], [Denticion], [Cuadrante]) VALUES (72, N'Temporal', 7)
INSERT [dbo].[PiezaDental] ([NumeroPieza], [Denticion], [Cuadrante]) VALUES (73, N'Temporal', 7)
INSERT [dbo].[PiezaDental] ([NumeroPieza], [Denticion], [Cuadrante]) VALUES (74, N'Temporal', 7)
INSERT [dbo].[PiezaDental] ([NumeroPieza], [Denticion], [Cuadrante]) VALUES (75, N'Temporal', 7)
INSERT [dbo].[PiezaDental] ([NumeroPieza], [Denticion], [Cuadrante]) VALUES (81, N'Temporal', 8)
INSERT [dbo].[PiezaDental] ([NumeroPieza], [Denticion], [Cuadrante]) VALUES (82, N'Temporal', 8)
INSERT [dbo].[PiezaDental] ([NumeroPieza], [Denticion], [Cuadrante]) VALUES (83, N'Temporal', 8)
INSERT [dbo].[PiezaDental] ([NumeroPieza], [Denticion], [Cuadrante]) VALUES (84, N'Temporal', 8)
INSERT [dbo].[PiezaDental] ([NumeroPieza], [Denticion], [Cuadrante]) VALUES (85, N'Temporal', 8)
GO

-- Roles y permisos (ver 07_migracion_rol_aplicacion.sql)
CREATE ROLE [rol_aplicacion];
DENY INSERT ON [dbo].[HistorialTurno] TO [rol_aplicacion];
DENY UPDATE ON [dbo].[Auditoria] TO [rol_aplicacion];
DENY UPDATE ON [dbo].[ConsultaAclaracion] TO [rol_aplicacion];
DENY UPDATE ON [dbo].[HistorialTurno] TO [rol_aplicacion];
GRANT DELETE ON [dbo].[Arancel] TO [rol_aplicacion];
GRANT DELETE ON [dbo].[Disponibilidad] TO [rol_aplicacion];
GRANT DELETE ON [dbo].[ListaArancel] TO [rol_aplicacion];
GRANT DELETE ON [dbo].[PagoCargo] TO [rol_aplicacion];
GRANT DELETE ON [dbo].[Procedimiento] TO [rol_aplicacion];
GRANT EXECUTE ON SCHEMA::[dbo] TO [rol_aplicacion];
GRANT INSERT ON SCHEMA::[dbo] TO [rol_aplicacion];
GRANT SELECT ON SCHEMA::[dbo] TO [rol_aplicacion];
GRANT UPDATE ON SCHEMA::[dbo] TO [rol_aplicacion];
GO

