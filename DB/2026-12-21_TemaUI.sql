-- ============================================================
-- 2026-12-21 — Tema de la interfaz web configurable por sitio
-- ------------------------------------------------------------
-- IOT_ControlDeSitio.TemaUI: tema visual por defecto del portal
--   'CLARO'  → tema claro (default de sitios nuevos)
--   'OSCURO' → tema oscuro
--   NULL     → igual a CLARO (fallback en el front)
-- La preferencia manual del usuario (toggle) vive en el navegador
-- y tiene prioridad sobre el default del sitio.
-- Idempotente — seguro de re-ejecutar.
-- ============================================================

USE Datapark;
GO

-- 1) Columna nueva (aditiva)
IF NOT EXISTS (
    SELECT 1 FROM sys.columns
    WHERE object_id = OBJECT_ID('dbo.IOT_ControlDeSitio')
      AND name = 'TemaUI'
)
BEGIN
    ALTER TABLE dbo.IOT_ControlDeSitio
        ADD TemaUI NVARCHAR(10) NULL;
END
GO

-- Default: CLARO (acordado — sitios nuevos arrancan en claro)
UPDATE dbo.IOT_ControlDeSitio
SET TemaUI = 'CLARO'
WHERE TemaUI IS NULL OR TemaUI NOT IN ('CLARO', 'OSCURO');
GO

-- 2) ObtenerConfigSitio — TemaUI al final del resultset (aditivo)
CREATE OR ALTER PROCEDURE [dbo].[IOT_sp_ObtenerConfigSitio]
AS
BEGIN
    SET NOCOUNT ON;
    SELECT TOP 1
        Id, NombreComercial, RazonSocial, NIT, NRC,
        Direccion, Municipio, Departamento, Pais,
        Telefono, Telefono2, Email,
        GiroActividad, CodigoActividad,
        RepresentanteLegal, LogoUrl, ColorPrimario,
        Slogan, SitioWeb,
        TemaUI
    FROM IOT_ControlDeSitio
    WHERE Activo = 1
    ORDER BY Id ASC;
END
GO

-- 3) ActualizarConfigSitio — @TemaUI opcional; NULL conserva el valor
CREATE OR ALTER PROCEDURE [dbo].[IOT_sp_ActualizarConfigSitio]
    @Id                 INT,
    @NombreComercial    NVARCHAR(200),
    @RazonSocial        NVARCHAR(200),
    @NIT                NVARCHAR(50)  = NULL,
    @NRC                NVARCHAR(50)  = NULL,
    @Direccion          NVARCHAR(500) = NULL,
    @Municipio          NVARCHAR(100) = NULL,
    @Departamento       NVARCHAR(100) = NULL,
    @Pais               NVARCHAR(50)  = 'El Salvador',
    @Telefono           NVARCHAR(50)  = NULL,
    @Telefono2          NVARCHAR(50)  = NULL,
    @Email              NVARCHAR(200) = NULL,
    @GiroActividad      NVARCHAR(200) = NULL,
    @CodigoActividad    NVARCHAR(10)  = NULL,
    @RepresentanteLegal NVARCHAR(200) = NULL,
    @LogoUrl            NVARCHAR(500) = NULL,
    @ColorPrimario      NVARCHAR(7)   = '#3b82f6',
    @Slogan             NVARCHAR(300) = NULL,
    @SitioWeb           NVARCHAR(200) = NULL,
    @TemaUI             NVARCHAR(10)  = NULL
AS
BEGIN
    SET NOCOUNT ON;
    BEGIN TRY
        UPDATE IOT_ControlDeSitio SET
            NombreComercial    = @NombreComercial,
            RazonSocial        = @RazonSocial,
            NIT                = @NIT,
            NRC                = @NRC,
            Direccion          = @Direccion,
            Municipio          = @Municipio,
            Departamento       = @Departamento,
            Pais               = @Pais,
            Telefono           = @Telefono,
            Telefono2          = @Telefono2,
            Email              = @Email,
            GiroActividad      = @GiroActividad,
            CodigoActividad    = @CodigoActividad,
            RepresentanteLegal = @RepresentanteLegal,
            LogoUrl            = @LogoUrl,
            ColorPrimario      = @ColorPrimario,
            Slogan             = @Slogan,
            SitioWeb           = @SitioWeb,
            TemaUI             = ISNULL(@TemaUI, TemaUI),
            FechaModificacion  = GETDATE()
        WHERE Id = @Id;

        SELECT 1 AS Exitoso, 'Configuración actualizada' AS Mensaje;
    END TRY
    BEGIN CATCH
        SELECT 0 AS Exitoso, ERROR_MESSAGE() AS Mensaje;
    END CATCH
END
GO
