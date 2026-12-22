-- =============================================================
-- 2026-12-22 — Config del sitio: TotalEspacios editable
-- -------------------------------------------------------------
-- IOT_sp_ObtenerConfigSitio: agrega TotalEspacios al resultset
-- (columna nueva AL FINAL — lectores por nombre no se afectan).
-- IOT_sp_ActualizarConfigSitio: nuevo param opcional
-- @TotalEspacios (NULL = conserva el valor actual).
-- =============================================================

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
        TemaUI,
        TotalEspacios
    FROM IOT_ControlDeSitio
    WHERE Activo = 1
    ORDER BY Id ASC;
END
GO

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
    @TemaUI             NVARCHAR(10)  = NULL,
    @TotalEspacios      INT           = NULL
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
            TotalEspacios      = ISNULL(@TotalEspacios, TotalEspacios),
            FechaModificacion  = GETDATE()
        WHERE Id = @Id;

        SELECT 1 AS Exitoso, 'Configuración actualizada' AS Mensaje;
    END TRY
    BEGIN CATCH
        SELECT 0 AS Exitoso, ERROR_MESSAGE() AS Mensaje;
    END CATCH
END
GO
