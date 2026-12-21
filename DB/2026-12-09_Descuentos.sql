-- ============================================================
-- FECHA:    2026-12-09
-- MÓDULO:   Descuentos en tickets de parqueo
-- CAMBIOS:
--   1. Nueva tabla  IOT_TiposDescuentos (catálogo dinámico)
--   2. Nueva columna IOT_Vehiculos.Descuento ('0' = sin descuento)
--   3. Nuevos tipos de log: DESCUENTO_APLICADO, DESCUENTO_REMOVIDO,
--      DESCUENTO_CATALOGO
--   4. SPs nuevos: IOT_sp_ListarTiposDescuentos,
--      IOT_sp_CrearTipoDescuento, IOT_sp_ActualizarTipoDescuento,
--      IOT_sp_AplicarDescuento, IOT_sp_QuitarDescuento
--   5. ALTER IOT_sp_CalcularMonto (aplica el descuento al cobrar)
-- NOTAS:
--   - Script idempotente: se puede re-ejecutar sin errores.
--   - Extraviados (E/EP) NO admiten descuento.
--   - Redondeo del monto final SIEMPRE hacia arriba a múltiplo
--     de $0.05 (monedas: 0.05, 0.10, 0.25, 1.00).
-- EJECUTAR EN: Datapark (MiniPC servidor de parqueos)
-- IMPORTANTE ENCODING: el archivo está en UTF-8 con BOM.
--   - SSMS: abrir y ejecutar normal (respeta UTF-8).
--   - sqlcmd: usar flag -f 65001  →  sqlcmd -i archivo.sql -f 65001
--     (sin el flag los acentos/ñ de los SPs quedan corruptos: 'ó'→'Ã³')
-- ============================================================
SET NOCOUNT ON;
GO

-- ============================================================
-- 1. TABLA CATÁLOGO DE DESCUENTOS
--    Codigo        → 'A10', 'B1', etc. (único)
--    TipoDescuento → 'PORCENTAJE' (Valor = %) | 'TIEMPO' (Valor = minutos)
-- ============================================================
IF OBJECT_ID('dbo.IOT_TiposDescuentos', 'U') IS NULL
BEGIN
    CREATE TABLE dbo.IOT_TiposDescuentos
    (
        Id                  INT IDENTITY(1,1) NOT NULL PRIMARY KEY,
        Codigo              VARCHAR(10)  NOT NULL,
        TipoDescuento       VARCHAR(20)  NOT NULL,
        Valor               DECIMAL(10,2) NOT NULL,
        Descripcion         NVARCHAR(200) NULL,
        Activo              BIT NOT NULL DEFAULT 1,
        FechaCreacion       DATETIME NOT NULL DEFAULT GETDATE(),
        FechaModificacion   DATETIME NOT NULL DEFAULT GETDATE(),
        UsuarioModificacion VARCHAR(100) NULL,
        CONSTRAINT UQ_IOT_TiposDescuentos_Codigo UNIQUE (Codigo),
        CONSTRAINT CK_IOT_TiposDescuentos_Tipo CHECK (TipoDescuento IN ('PORCENTAJE','TIEMPO'))
    );
    PRINT '✓ Tabla IOT_TiposDescuentos creada';
END
ELSE
    PRINT '- Tabla IOT_TiposDescuentos ya existía';
GO

-- ============================================================
-- 2. CATÁLOGO INICIAL (según tabla del negocio)
--    A10-A100  → porcentaje (pasos de 5)
--    B1-B10    → minutos (pasos de 30)
-- ============================================================
IF NOT EXISTS (SELECT 1 FROM dbo.IOT_TiposDescuentos WHERE Codigo = 'A10')
BEGIN
    INSERT INTO dbo.IOT_TiposDescuentos (Codigo, TipoDescuento, Valor, Descripcion) VALUES
    ('A10',  'PORCENTAJE', 10,  '10% de descuento'),
    ('A15',  'PORCENTAJE', 15,  '15% de descuento'),
    ('A20',  'PORCENTAJE', 20,  '20% de descuento'),
    ('A25',  'PORCENTAJE', 25,  '25% de descuento'),
    ('A30',  'PORCENTAJE', 30,  '30% de descuento'),
    ('A35',  'PORCENTAJE', 35,  '35% de descuento'),
    ('A40',  'PORCENTAJE', 40,  '40% de descuento'),
    ('A45',  'PORCENTAJE', 45,  '45% de descuento'),
    ('A50',  'PORCENTAJE', 50,  '50% de descuento'),
    ('A55',  'PORCENTAJE', 55,  '55% de descuento'),
    ('A60',  'PORCENTAJE', 60,  '60% de descuento'),
    ('A65',  'PORCENTAJE', 65,  '65% de descuento'),
    ('A70',  'PORCENTAJE', 70,  '70% de descuento'),
    ('A75',  'PORCENTAJE', 75,  '75% de descuento'),
    ('A80',  'PORCENTAJE', 80,  '80% de descuento'),
    ('A85',  'PORCENTAJE', 85,  '85% de descuento'),
    ('A90',  'PORCENTAJE', 90,  '90% de descuento'),
    ('A95',  'PORCENTAJE', 95,  '95% de descuento'),
    ('A100', 'PORCENTAJE', 100, '100% de descuento'),
    ('B1',   'TIEMPO', 30,  '30 minutos'),
    ('B2',   'TIEMPO', 60,  '1 Hora'),
    ('B3',   'TIEMPO', 90,  '1 hora 30 minutos'),
    ('B4',   'TIEMPO', 120, '2 Horas'),
    ('B5',   'TIEMPO', 150, '2 horas 30 minutos'),
    ('B6',   'TIEMPO', 180, '3 Horas'),
    ('B7',   'TIEMPO', 210, '3 horas 30 minutos'),
    ('B8',   'TIEMPO', 240, '4 Horas'),
    ('B9',   'TIEMPO', 270, '4 horas 30 minutos'),
    ('B10',  'TIEMPO', 300, '5 Horas');
    PRINT '✓ Catálogo inicial de descuentos insertado (29 códigos)';
END
ELSE
    PRINT '- Catálogo de descuentos ya tenía datos';
GO

-- ============================================================
-- 3. COLUMNA Descuento EN IOT_Vehiculos
--    '0' = sin descuento · otro valor = código de IOT_TiposDescuentos
-- ============================================================
IF COL_LENGTH('dbo.IOT_Vehiculos', 'Descuento') IS NULL
BEGIN
    ALTER TABLE dbo.IOT_Vehiculos
        ADD Descuento VARCHAR(10) NOT NULL
            CONSTRAINT DF_IOT_Vehiculos_Descuento DEFAULT '0';
    PRINT '✓ Columna IOT_Vehiculos.Descuento agregada';
END
ELSE
    PRINT '- Columna IOT_Vehiculos.Descuento ya existía';
GO

-- ============================================================
-- 4. TIPOS DE LOG NUEVOS (IOT_TiposLogs)
-- ============================================================
IF NOT EXISTS (SELECT 1 FROM dbo.IOT_TiposLogs WHERE Nombre = 'DESCUENTO_APLICADO')
    INSERT INTO dbo.IOT_TiposLogs (Nombre, Descripcion, Activo, Prioridad)
    VALUES ('DESCUENTO_APLICADO', 'Descuento aplicado a un ticket', 1, 'MEDIA');

IF NOT EXISTS (SELECT 1 FROM dbo.IOT_TiposLogs WHERE Nombre = 'DESCUENTO_REMOVIDO')
    INSERT INTO dbo.IOT_TiposLogs (Nombre, Descripcion, Activo, Prioridad)
    VALUES ('DESCUENTO_REMOVIDO', 'Descuento removido de un ticket', 1, 'MEDIA');

IF NOT EXISTS (SELECT 1 FROM dbo.IOT_TiposLogs WHERE Nombre = 'DESCUENTO_CATALOGO')
    INSERT INTO dbo.IOT_TiposLogs (Nombre, Descripcion, Activo, Prioridad)
    VALUES ('DESCUENTO_CATALOGO', 'Creación/edición de tipo de descuento en catálogo', 1, 'BAJA');

PRINT '✓ Tipos de log de descuentos verificados';
GO

-- ============================================================
-- 5. SP: LISTAR CATÁLOGO
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.IOT_sp_ListarTiposDescuentos
    @SoloActivos BIT = 1
AS
BEGIN
    SET NOCOUNT ON;
    SELECT Id, Codigo, TipoDescuento, Valor, Descripcion, Activo,
           FechaCreacion, FechaModificacion, UsuarioModificacion
    FROM dbo.IOT_TiposDescuentos
    WHERE @SoloActivos = 0 OR Activo = 1
    ORDER BY TipoDescuento, Valor;
END
GO

-- ============================================================
-- 6. SP: CREAR TIPO DE DESCUENTO EN CATÁLOGO
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.IOT_sp_CrearTipoDescuento
    @Codigo         VARCHAR(10),
    @TipoDescuento  VARCHAR(20),
    @Valor          DECIMAL(10,2),
    @Descripcion    NVARCHAR(200) = NULL,
    @Usuario        VARCHAR(100)  = NULL
AS
BEGIN
    SET NOCOUNT ON;

    SET @Codigo = UPPER(LTRIM(RTRIM(ISNULL(@Codigo,''))));
    SET @TipoDescuento = UPPER(LTRIM(RTRIM(ISNULL(@TipoDescuento,''))));

    IF @Codigo = '' OR @TipoDescuento = ''
    BEGIN
        SELECT 0 AS Exitoso, 'Código y tipo de descuento son requeridos' AS Mensaje, NULL AS Id;
        RETURN;
    END

    IF @TipoDescuento NOT IN ('PORCENTAJE','TIEMPO')
    BEGIN
        SELECT 0 AS Exitoso, 'TipoDescuento debe ser PORCENTAJE o TIEMPO' AS Mensaje, NULL AS Id;
        RETURN;
    END

    IF @TipoDescuento = 'PORCENTAJE' AND (@Valor <= 0 OR @Valor > 100)
    BEGIN
        SELECT 0 AS Exitoso, 'El porcentaje debe estar entre 1 y 100' AS Mensaje, NULL AS Id;
        RETURN;
    END

    IF @TipoDescuento = 'TIEMPO' AND @Valor <= 0
    BEGIN
        SELECT 0 AS Exitoso, 'Los minutos de descuento deben ser mayores a 0' AS Mensaje, NULL AS Id;
        RETURN;
    END

    IF EXISTS (SELECT 1 FROM dbo.IOT_TiposDescuentos WHERE Codigo = @Codigo)
    BEGIN
        SELECT 0 AS Exitoso, 'Ya existe un descuento con ese código' AS Mensaje, NULL AS Id;
        RETURN;
    END

    INSERT INTO dbo.IOT_TiposDescuentos (Codigo, TipoDescuento, Valor, Descripcion, UsuarioModificacion)
    VALUES (@Codigo, @TipoDescuento, @Valor, @Descripcion, @Usuario);

    DECLARE @IdNuevo INT = SCOPE_IDENTITY();

    -- Log de catálogo (los parámetros de EXEC no admiten expresiones: se arma la variable)
    DECLARE @IdTipoLog INT = (SELECT Id FROM dbo.IOT_TiposLogs WHERE Nombre = 'DESCUENTO_CATALOGO' AND Activo = 1);
    DECLARE @DatosLog NVARCHAR(255) = 'Descuento creado: ' + @Codigo + ' (' + @TipoDescuento + ' ' + CAST(@Valor AS VARCHAR(20)) + ')' + ISNULL(' por ' + @Usuario, '');
    IF @IdTipoLog IS NOT NULL
        EXEC dbo.IOT_sp_RegistroLog
            @IdTipoLog        = @IdTipoLog,
            @Placa            = NULL,
            @IdDispositivo    = 'PORTAL',
            @DatosAdicionales = @DatosLog;

    SELECT 1 AS Exitoso, 'Descuento creado correctamente' AS Mensaje, @IdNuevo AS Id;
END
GO

-- ============================================================
-- 7. SP: ACTUALIZAR TIPO DE DESCUENTO
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.IOT_sp_ActualizarTipoDescuento
    @Id             INT,
    @Codigo         VARCHAR(10),
    @TipoDescuento  VARCHAR(20),
    @Valor          DECIMAL(10,2),
    @Descripcion    NVARCHAR(200) = NULL,
    @Activo         BIT = 1,
    @Usuario        VARCHAR(100)  = NULL
AS
BEGIN
    SET NOCOUNT ON;

    SET @Codigo = UPPER(LTRIM(RTRIM(ISNULL(@Codigo,''))));
    SET @TipoDescuento = UPPER(LTRIM(RTRIM(ISNULL(@TipoDescuento,''))));

    IF NOT EXISTS (SELECT 1 FROM dbo.IOT_TiposDescuentos WHERE Id = @Id)
    BEGIN
        SELECT 0 AS Exitoso, 'No se encontró el descuento' AS Mensaje;
        RETURN;
    END

    IF @TipoDescuento NOT IN ('PORCENTAJE','TIEMPO')
    BEGIN
        SELECT 0 AS Exitoso, 'TipoDescuento debe ser PORCENTAJE o TIEMPO' AS Mensaje;
        RETURN;
    END

    IF @TipoDescuento = 'PORCENTAJE' AND (@Valor <= 0 OR @Valor > 100)
    BEGIN
        SELECT 0 AS Exitoso, 'El porcentaje debe estar entre 1 y 100' AS Mensaje;
        RETURN;
    END

    IF @TipoDescuento = 'TIEMPO' AND @Valor <= 0
    BEGIN
        SELECT 0 AS Exitoso, 'Los minutos de descuento deben ser mayores a 0' AS Mensaje;
        RETURN;
    END

    IF EXISTS (SELECT 1 FROM dbo.IOT_TiposDescuentos WHERE Codigo = @Codigo AND Id <> @Id)
    BEGIN
        SELECT 0 AS Exitoso, 'Ya existe otro descuento con ese código' AS Mensaje;
        RETURN;
    END

    UPDATE dbo.IOT_TiposDescuentos
    SET Codigo              = @Codigo,
        TipoDescuento       = @TipoDescuento,
        Valor               = @Valor,
        Descripcion         = @Descripcion,
        Activo              = @Activo,
        FechaModificacion   = GETDATE(),
        UsuarioModificacion = @Usuario
    WHERE Id = @Id;

    -- Log de catálogo
    DECLARE @IdTipoLog INT = (SELECT Id FROM dbo.IOT_TiposLogs WHERE Nombre = 'DESCUENTO_CATALOGO' AND Activo = 1);
    DECLARE @DatosLog NVARCHAR(255) = 'Descuento actualizado: ' + @Codigo + ' (' + @TipoDescuento + ' ' + CAST(@Valor AS VARCHAR(20)) + ', Activo=' + CAST(@Activo AS VARCHAR(1)) + ')' + ISNULL(' por ' + @Usuario, '');
    IF @IdTipoLog IS NOT NULL
        EXEC dbo.IOT_sp_RegistroLog
            @IdTipoLog        = @IdTipoLog,
            @Placa            = NULL,
            @IdDispositivo    = 'PORTAL',
            @DatosAdicionales = @DatosLog;

    SELECT 1 AS Exitoso, 'Descuento actualizado correctamente' AS Mensaje;
END
GO

-- ============================================================
-- 8. SP: APLICAR DESCUENTO A UN TICKET
--    - Solo tickets DENTRO y sin pago registrado
--    - Extraviados (E/EP) no admiten descuento
--    - Un ticket solo puede tener 1 descuento (se puede sobrescribir)
--    - Deja registro en IOT_Logs
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.IOT_sp_AplicarDescuento
    @Placa           NVARCHAR(50),
    @CodigoDescuento VARCHAR(10),
    @IdOperador      INT           = NULL,
    @NombreOperador  NVARCHAR(100) = NULL,
    @IdDispositivo   NVARCHAR(50)  = NULL
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @IdVehiculo   INT;
    DECLARE @bitPaid      INT;
    DECLARE @strRateKey   NVARCHAR(200);
    DECLARE @DescAnterior VARCHAR(10);
    DECLARE @TipoDesc     VARCHAR(20);
    DECLARE @ValorDesc    DECIMAL(10,2);

    SET @CodigoDescuento = UPPER(LTRIM(RTRIM(ISNULL(@CodigoDescuento,''))));

    -- Validar que el ticket exista y esté DENTRO
    SELECT @IdVehiculo = Id,
           @bitPaid    = ISNULL(bitPaid, 0),
           @strRateKey = ISNULL(strRateKey, 'L'),
           @DescAnterior = ISNULL(Descuento, '0')
    FROM dbo.IOT_Vehiculos
    WHERE Placa = @Placa AND Estado = 'DENTRO';

    IF @IdVehiculo IS NULL
    BEGIN
        SELECT 0 AS Exitoso, 'No se encontró el vehículo con esa placa o ya salió del parqueo' AS Mensaje,
               NULL AS IdVehiculo, NULL AS DescuentoAnterior, NULL AS DescuentoAplicado, NULL AS TipoDescuento, NULL AS ValorDescuento;
        RETURN;
    END

    IF @bitPaid = 1
    BEGIN
        SELECT 0 AS Exitoso, 'El ticket ya tiene un pago registrado, no se puede aplicar descuento' AS Mensaje,
               @IdVehiculo AS IdVehiculo, @DescAnterior AS DescuentoAnterior, NULL AS DescuentoAplicado, NULL AS TipoDescuento, NULL AS ValorDescuento;
        RETURN;
    END

    -- Extraviados no admiten descuento
    IF @strRateKey IN ('E','EP')
    BEGIN
        SELECT 0 AS Exitoso, 'Los tickets extraviados no admiten descuento' AS Mensaje,
               @IdVehiculo AS IdVehiculo, @DescAnterior AS DescuentoAnterior, NULL AS DescuentoAplicado, NULL AS TipoDescuento, NULL AS ValorDescuento;
        RETURN;
    END

    -- Validar código en catálogo
    SELECT @TipoDesc = TipoDescuento, @ValorDesc = Valor
    FROM dbo.IOT_TiposDescuentos
    WHERE Codigo = @CodigoDescuento AND Activo = 1;

    IF @TipoDesc IS NULL
    BEGIN
        SELECT 0 AS Exitoso, 'El código de descuento no existe o está inactivo' AS Mensaje,
               @IdVehiculo AS IdVehiculo, @DescAnterior AS DescuentoAnterior, NULL AS DescuentoAplicado, NULL AS TipoDescuento, NULL AS ValorDescuento;
        RETURN;
    END

    -- Aplicar (sobrescribe si ya tenía otro)
    UPDATE dbo.IOT_Vehiculos
    SET Descuento = @CodigoDescuento
    WHERE Id = @IdVehiculo;

    -- Log
    DECLARE @IdTipoLog INT = (SELECT Id FROM dbo.IOT_TiposLogs WHERE Nombre = 'DESCUENTO_APLICADO' AND Activo = 1);
    DECLARE @IdDisp    NVARCHAR(50) = ISNULL(@IdDispositivo, 'PORTAL');
    DECLARE @DatosLog  NVARCHAR(255) = 'Descuento ' + @CodigoDescuento + ' (' + @TipoDesc + ' ' + CAST(@ValorDesc AS VARCHAR(20)) + ') aplicado a ticket #' + CAST(@IdVehiculo AS VARCHAR(10))
                                + CASE WHEN @DescAnterior <> '0' THEN ' (reemplazó a ' + @DescAnterior + ')' ELSE '' END
                                + ISNULL(' por ' + @NombreOperador, '');
    IF @IdTipoLog IS NOT NULL
        EXEC dbo.IOT_sp_RegistroLog
            @IdTipoLog        = @IdTipoLog,
            @Placa            = @Placa,
            @IdDispositivo    = @IdDisp,
            @DatosAdicionales = @DatosLog;

    SELECT 1 AS Exitoso,
           CASE WHEN @DescAnterior <> '0'
                THEN 'Descuento ' + @CodigoDescuento + ' aplicado (reemplazó a ' + @DescAnterior + ')'
                ELSE 'Descuento ' + @CodigoDescuento + ' aplicado correctamente' END AS Mensaje,
           @IdVehiculo   AS IdVehiculo,
           @DescAnterior AS DescuentoAnterior,
           @CodigoDescuento AS DescuentoAplicado,
           @TipoDesc     AS TipoDescuento,
           @ValorDesc    AS ValorDescuento;
END
GO

-- ============================================================
-- 9. SP: QUITAR DESCUENTO DE UN TICKET
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.IOT_sp_QuitarDescuento
    @Placa           NVARCHAR(50),
    @IdOperador      INT           = NULL,
    @NombreOperador  NVARCHAR(100) = NULL,
    @IdDispositivo   NVARCHAR(50)  = NULL
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @IdVehiculo   INT;
    DECLARE @bitPaid      INT;
    DECLARE @DescAnterior VARCHAR(10);

    SELECT @IdVehiculo = Id,
           @bitPaid    = ISNULL(bitPaid, 0),
           @DescAnterior = ISNULL(Descuento, '0')
    FROM dbo.IOT_Vehiculos
    WHERE Placa = @Placa AND Estado = 'DENTRO';

    IF @IdVehiculo IS NULL
    BEGIN
        SELECT 0 AS Exitoso, 'No se encontró el vehículo con esa placa o ya salió del parqueo' AS Mensaje, NULL AS IdVehiculo, NULL AS DescuentoRemovido;
        RETURN;
    END

    IF @bitPaid = 1
    BEGIN
        SELECT 0 AS Exitoso, 'El ticket ya tiene un pago registrado, no se puede quitar el descuento' AS Mensaje, @IdVehiculo AS IdVehiculo, @DescAnterior AS DescuentoRemovido;
        RETURN;
    END

    IF @DescAnterior = '0'
    BEGIN
        SELECT 0 AS Exitoso, 'El ticket no tiene descuento aplicado' AS Mensaje, @IdVehiculo AS IdVehiculo, NULL AS DescuentoRemovido;
        RETURN;
    END

    UPDATE dbo.IOT_Vehiculos SET Descuento = '0' WHERE Id = @IdVehiculo;

    DECLARE @IdTipoLog INT = (SELECT Id FROM dbo.IOT_TiposLogs WHERE Nombre = 'DESCUENTO_REMOVIDO' AND Activo = 1);
    DECLARE @IdDisp    NVARCHAR(50) = ISNULL(@IdDispositivo, 'PORTAL');
    DECLARE @DatosLog  NVARCHAR(255) = 'Descuento ' + @DescAnterior + ' removido del ticket #' + CAST(@IdVehiculo AS VARCHAR(10)) + ISNULL(' por ' + @NombreOperador, '');
    IF @IdTipoLog IS NOT NULL
        EXEC dbo.IOT_sp_RegistroLog
            @IdTipoLog        = @IdTipoLog,
            @Placa            = @Placa,
            @IdDispositivo    = @IdDisp,
            @DatosAdicionales = @DatosLog;

    SELECT 1 AS Exitoso, 'Descuento ' + @DescAnterior + ' removido correctamente' AS Mensaje,
           @IdVehiculo AS IdVehiculo, @DescAnterior AS DescuentoRemovido;
END
GO

-- ============================================================
-- 10. ALTER IOT_sp_CalcularMonto
--     Integra el descuento del ticket en el cálculo:
--       TIEMPO     → resta minutos al tiempo cobrable ANTES de tarifar
--       PORCENTAJE → rebaja el monto final calculado
--     Redondeo final hacia ARRIBA a múltiplo de $0.05.
--     Columnas extra en el resultset: Descuento, TipoDescuento,
--       ValorDescuento, MontoSinDescuento (aditivas, no rompen nada).
-- ============================================================
CREATE OR ALTER PROCEDURE [dbo].[IOT_sp_CalcularMonto]
    @Placa NVARCHAR(50)
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @FechaEntrada           DATETIME;
    DECLARE @FechaPago              DATETIME;
    DECLARE @FechaActual            DATETIME = GETDATE();
    DECLARE @TiempoTotalMinutos     INT;
    DECLARE @TiempoCobrableMinutos  INT;
    DECLARE @strRateKey             VARCHAR(10);
    DECLARE @CobroIndefinido        BIT;
    DECLARE @Precio1Hora            DECIMAL(10,2);
    DECLARE @Precio2Horas           DECIMAL(10,2);
    DECLARE @PrecioDiaCompleto      DECIMAL(10,2);
    DECLARE @PrecioPorHora          DECIMAL(10,2);
    DECLARE @MontoCalculado         DECIMAL(10,2);
    DECLARE @MontoSinDescuento      DECIMAL(10,2);
    DECLARE @YaPago                 BIT = 0;

    -- Descuento del ticket ('0' = sin descuento)
    DECLARE @Descuento              VARCHAR(10);
    DECLARE @TipoDescuento          VARCHAR(20)  = NULL;
    DECLARE @ValorDescuento         DECIMAL(10,2) = 0;

    -- Leer tiempos de gracia desde la tabla (con fallback si no existe)
    DECLARE @GraciaEntradaMinutos INT = ISNULL(
        (SELECT TiempoMinutos FROM IOT_ConfiguracionTiemposGracia
         WHERE TipoGracia = 'ENTRADA' AND Activo = 1), 1);

    DECLARE @GraciaSalidaMinutos INT = ISNULL(
        (SELECT TiempoMinutos FROM IOT_ConfiguracionTiemposGracia
         WHERE TipoGracia = 'SALIDA' AND Activo = 1), 15);

    -- Obtener datos del vehículo
    SELECT
        @FechaEntrada = FechaEntrada,
        @FechaPago    = FechaPago,
        @YaPago       = CASE WHEN bitPaid = 1 THEN 1 ELSE 0 END,
        @strRateKey   = ISNULL(strRateKey, 'L'),
        @Descuento    = ISNULL(Descuento, '0')
    FROM dbo.IOT_Vehiculos
    WHERE Placa = @Placa AND Estado = 'DENTRO';

    IF @FechaEntrada IS NULL
    BEGIN
        SELECT 0 AS TiempoTotalMinutos, 0 AS TiempoCobrableMinutos,
               0.00 AS MontoCalculado, 0.00 AS PrecioPorHora,
               0.00 AS PrecioMinimo, 0 AS YaPago, 'ERROR' AS EstadoCobro,
               '0' AS Descuento, NULL AS TipoDescuento, 0.00 AS ValorDescuento,
               0.00 AS MontoSinDescuento;
        RETURN;
    END

    -- Resolver el descuento contra el catálogo (solo activos).
    -- Si el código guardado ya no existe/está inactivo, se ignora.
    IF @Descuento <> '0' AND @Descuento <> ''
    BEGIN
        SELECT TOP 1 @TipoDescuento = TipoDescuento, @ValorDescuento = Valor
        FROM dbo.IOT_TiposDescuentos
        WHERE Codigo = @Descuento AND Activo = 1;

        IF @TipoDescuento IS NULL SET @Descuento = '0';
    END
    ELSE
        SET @Descuento = '0';

    -- ============================================================
    -- CASO ESPECIAL: Tickets Extraviados (E y EP) - monto fijo
    -- (NO admiten descuento)
    -- ============================================================
    IF @strRateKey IN ('E', 'EP')
    BEGIN
        DECLARE @MontoFijo DECIMAL(10,2);

        SELECT TOP 1 @MontoFijo = ISNULL(Precio1Hora, 0.00)
        FROM dbo.IOT_Tarifas
        WHERE Activa = 1 AND strRateKey = @strRateKey;

        SET @TiempoTotalMinutos = DATEDIFF(MINUTE, @FechaEntrada, @FechaActual);

        IF @YaPago = 1
        BEGIN
            DECLARE @MinutosDesdePagoFijo INT = DATEDIFF(MINUTE, @FechaPago, @FechaActual);
            IF @MinutosDesdePagoFijo <= @GraciaSalidaMinutos
            BEGIN
                SELECT
                    @TiempoTotalMinutos    AS TiempoTotalMinutos,
                    0                      AS TiempoCobrableMinutos,
                    0.00                   AS MontoCalculado,
                    @MontoFijo             AS PrecioPorHora,
                    @MontoFijo             AS PrecioMinimo,
                    1                      AS YaPago,
                    'GRACIA_SALIDA'        AS EstadoCobro,
                    '0'                    AS Descuento,
                    NULL                   AS TipoDescuento,
                    0.00                   AS ValorDescuento,
                    0.00                   AS MontoSinDescuento;
                RETURN;
            END
            ELSE
            BEGIN
                SELECT
                    @TiempoTotalMinutos                              AS TiempoTotalMinutos,
                    @MinutosDesdePagoFijo - @GraciaSalidaMinutos    AS TiempoCobrableMinutos,
                    @MontoFijo                                       AS MontoCalculado,
                    @MontoFijo                                       AS PrecioPorHora,
                    @MontoFijo                                       AS PrecioMinimo,
                    1                                                AS YaPago,
                    'DEBE_PAGAR'                                     AS EstadoCobro,
                    '0'                                              AS Descuento,
                    NULL                                             AS TipoDescuento,
                    0.00                                             AS ValorDescuento,
                    @MontoFijo                                       AS MontoSinDescuento;
                RETURN;
            END
        END
        ELSE
        BEGIN
            SELECT
                @TiempoTotalMinutos AS TiempoTotalMinutos,
                @TiempoTotalMinutos AS TiempoCobrableMinutos,
                @MontoFijo          AS MontoCalculado,
                @MontoFijo          AS PrecioPorHora,
                @MontoFijo          AS PrecioMinimo,
                0                   AS YaPago,
                'DEBE_PAGAR'        AS EstadoCobro,
                '0'                 AS Descuento,
                NULL                AS TipoDescuento,
                0.00                AS ValorDescuento,
                @MontoFijo          AS MontoSinDescuento;
            RETURN;
        END
    END

    -- ============================================================
    -- FLUJO NORMAL (todas las demás tarifas)
    -- ============================================================

    -- Obtener tarifa
    SELECT TOP 1
        @CobroIndefinido   = ISNULL(CobroIndefinido,   0),
        @PrecioPorHora     = ISNULL(PrecioPorHora,     1.50),
        @Precio1Hora       = ISNULL(Precio1Hora,       1.50),
        @Precio2Horas      = ISNULL(Precio2Horas,      3.00),
        @PrecioDiaCompleto = ISNULL(PrecioDiaCompleto,  4.50)
    FROM dbo.IOT_Tarifas
    WHERE Activa = 1 AND strRateKey = @strRateKey;

    IF @PrecioPorHora IS NULL
    BEGIN
        SELECT TOP 1
            @CobroIndefinido   = ISNULL(CobroIndefinido,   0),
            @PrecioPorHora     = ISNULL(PrecioPorHora,     1.50),
            @Precio1Hora       = ISNULL(Precio1Hora,       1.50),
            @Precio2Horas      = ISNULL(Precio2Horas,      3.00),
            @PrecioDiaCompleto = ISNULL(PrecioDiaCompleto,  4.50)
        FROM dbo.IOT_Tarifas WHERE Activa = 1 AND strRateKey = 'L';

        IF @PrecioPorHora IS NULL
        BEGIN
            SET @CobroIndefinido = 0; SET @PrecioPorHora = 1.50;
            SET @Precio1Hora = 1.50; SET @Precio2Horas = 3.00;
            SET @PrecioDiaCompleto = 4.50;
        END
    END

    SET @TiempoTotalMinutos = DATEDIFF(MINUTE, @FechaEntrada, @FechaActual);

    IF @YaPago = 0
    BEGIN
        IF @TiempoTotalMinutos <= @GraciaEntradaMinutos
        BEGIN
            SET @MontoCalculado = 0.00;
            SET @TiempoCobrableMinutos = 0;
        END
        ELSE
        BEGIN
            SET @TiempoCobrableMinutos = @TiempoTotalMinutos;
            IF @CobroIndefinido = 1
            BEGIN
                DECLARE @HorasCobrar INT = CEILING(@TiempoCobrableMinutos / 60.0);
                SET @MontoCalculado = @PrecioPorHora * @HorasCobrar;
            END
            ELSE
                SET @MontoCalculado = dbo.IOT_fn_CalcularMontoEscalonado(
                    @TiempoCobrableMinutos, @Precio1Hora, @Precio2Horas, @PrecioDiaCompleto);
        END
    END
    ELSE
    BEGIN
        DECLARE @MinutosDesdePago INT = DATEDIFF(MINUTE, @FechaPago, @FechaActual);
        IF @MinutosDesdePago <= @GraciaSalidaMinutos
        BEGIN
            SET @MontoCalculado = 0.00;
            SET @TiempoCobrableMinutos = 0;
        END
        ELSE
        BEGIN
            SET @TiempoCobrableMinutos = @MinutosDesdePago - @GraciaSalidaMinutos;
            IF @CobroIndefinido = 1
            BEGIN
                DECLARE @HorasAdicionales INT = CEILING(@TiempoCobrableMinutos / 60.0);
                SET @MontoCalculado = @PrecioPorHora * @HorasAdicionales;
            END
            ELSE
                SET @MontoCalculado = dbo.IOT_fn_CalcularMontoEscalonado(
                    @TiempoCobrableMinutos, @Precio1Hora, @Precio2Horas, @PrecioDiaCompleto);
        END
    END

    -- ============================================================
    -- APLICACIÓN DEL DESCUENTO
    -- ============================================================
    SET @MontoSinDescuento = @MontoCalculado;

    IF @Descuento <> '0' AND @MontoCalculado > 0
    BEGIN
        IF @TipoDescuento = 'TIEMPO'
        BEGIN
            -- Restar minutos al tiempo cobrable y recalcular
            DECLARE @TiempoConDesc INT =
                CASE WHEN @TiempoCobrableMinutos - CAST(@ValorDescuento AS INT) > 0
                     THEN @TiempoCobrableMinutos - CAST(@ValorDescuento AS INT)
                     ELSE 0 END;

            SET @TiempoCobrableMinutos = @TiempoConDesc;

            IF @TiempoConDesc = 0
                SET @MontoCalculado = 0.00;
            ELSE IF @CobroIndefinido = 1
                SET @MontoCalculado = @PrecioPorHora * CEILING(@TiempoConDesc / 60.0);
            ELSE
                SET @MontoCalculado = dbo.IOT_fn_CalcularMontoEscalonado(
                    @TiempoConDesc, @Precio1Hora, @Precio2Horas, @PrecioDiaCompleto);
        END
        ELSE IF @TipoDescuento = 'PORCENTAJE'
        BEGIN
            SET @MontoCalculado = @MontoCalculado * (100 - @ValorDescuento) / 100.0;
        END
    END

    -- Redondeo hacia ARRIBA a múltiplo de $0.05 (monedas: 0.05/0.10/0.25/1.00)
    SET @MontoCalculado = CEILING(CAST(@MontoCalculado AS DECIMAL(18,4)) * 20) / 20.0;
    SET @MontoSinDescuento = CEILING(CAST(ISNULL(@MontoSinDescuento,0) AS DECIMAL(18,4)) * 20) / 20.0;

    SELECT
        @TiempoTotalMinutos    AS TiempoTotalMinutos,
        @TiempoCobrableMinutos AS TiempoCobrableMinutos,
        @MontoCalculado        AS MontoCalculado,
        @PrecioPorHora         AS PrecioPorHora,
        @Precio1Hora           AS PrecioMinimo,
        @YaPago                AS YaPago,
        CASE
            WHEN @YaPago = 0 AND @TiempoTotalMinutos <= @GraciaEntradaMinutos THEN 'DEBE_PAGAR'
            WHEN @YaPago = 1 AND DATEDIFF(MINUTE, @FechaPago, @FechaActual) <= @GraciaSalidaMinutos THEN 'GRACIA_SALIDA'
            WHEN @MontoCalculado > 0 THEN 'DEBE_PAGAR'
            ELSE 'GRATIS'
        END AS EstadoCobro,
        @Descuento             AS Descuento,
        @TipoDescuento         AS TipoDescuento,
        @ValorDescuento        AS ValorDescuento,
        @MontoSinDescuento     AS MontoSinDescuento;
END
GO

PRINT '════════════════════════════════════════════════';
PRINT '✓ Módulo de Descuentos instalado correctamente';
PRINT '════════════════════════════════════════════════';
GO
