-- ============================================================
-- TARJETAS RECARGABLES (strRateKey = 'TR') — Datapark IOT
-- ============================================================
-- Fecha: 2026-12-17
--
-- QUÉ CREA:
--   Tablas:
--     IOT_NivelesTarjetaRecargable   catálogo de niveles (NORMAL, VIP)
--     IOT_TarjetasRecargables        tarjetas con saldo prepago
--     IOT_MovimientosTarjeta         ledger de saldo (RECARGA/DEBITO/AJUSTE)
--   Columnas nuevas en IOT_Vehiculos:
--     MontoDebitoTarjeta DECIMAL NULL  (parte del pago que salió del saldo)
--   Datos:
--     IOT_Tarifas    + strRateKey 'TR' (seed = precios de 'L', editable)
--     IOT_OperationType + 4 'Tarjeta Recargable'
--     IOT_TiposLogs  + TARJETA_RECARGA / TARJETA_DEBITO / TARJETA_CATALOGO
--   SPs nuevos: ver sección 5
--   ALTERs mínimos: IOT_sp_RegistrarEntrada, IOT_sp_CalcularMonto,
--                   IOT_sp_RegistrarPagoDesdeApp, IOT_sp_AplicarDescuento
--
-- LÓGICA DE NEGOCIO:
--   * La tarjeta recargable ES la placa: al entrar, el ticket nace con
--     Placa = CodigoTarjeta y strRateKey = 'TR'.
--   * Solo 1 sesión DENTRO por tarjeta (igual para NORMAL y VIP).
--   * Saldo $0 NO bloquea la entrada: al pagar, CalcularMonto informa
--     "sin fondos" (MensajeTarjeta / FondosSuficientes) y el ticket
--     puede pagarse en efectivo o recargándose en la estación.
--   * Pago de ticket TR (IOT_sp_RegistrarPagoDesdeApp, flujo actual):
--     debita MIN(saldo, total) de la tarjeta y el resto pasa por caja.
--   * Pago de CUALQUIER ticket con tarjeta (IOT_sp_PagarConTarjetaRecargable):
--     TODO-o-NADA — el saldo debe cubrir el total; OperationType = 4.
--   * Recargas (efectivo o tarjeta) quedan en IOT_MovimientosTarjeta con
--     MetodoPago — deben reportarse en el corte de caja (módulo futuro).
--   * Tickets TR NO admiten descuentos del catálogo (el saldo es el beneficio).
--   * Todo multi-sitio: niveles/tarifa se leen de tablas, nada hardcodeado.
--
-- ENCODING: guardar UTF-8 CON BOM. Ejecutar con:
--   sqlcmd -i 2026-12-17_TarjetasRecargables.sql -f 65001
--   (sin -f ni BOM los acentos quedan corruptos: ó → Ã³)
-- ============================================================

SET NOCOUNT ON;
GO

PRINT '=== Iniciando script TARJETAS RECARGABLES ===';
GO

-- ============================================================
-- 1. TABLAS
-- ============================================================

-- 1.1 Catálogo de niveles de tarjeta (NORMAL, VIP, y los que se agreguen)
IF NOT EXISTS (SELECT 1 FROM sys.tables WHERE name = 'IOT_NivelesTarjetaRecargable')
BEGIN
    CREATE TABLE dbo.IOT_NivelesTarjetaRecargable (
        Id            INT IDENTITY(1,1) PRIMARY KEY,
        Nombre        NVARCHAR(50)  NOT NULL,
        Descripcion   NVARCHAR(200) NULL,
        Activa        BIT           NOT NULL DEFAULT 1,
        FechaCreacion DATETIME      NOT NULL DEFAULT GETDATE()
    );
    PRINT 'Tabla IOT_NivelesTarjetaRecargable creada';
END
GO

IF NOT EXISTS (SELECT 1 FROM dbo.IOT_NivelesTarjetaRecargable WHERE Nombre = 'NORMAL')
    INSERT INTO dbo.IOT_NivelesTarjetaRecargable (Nombre, Descripcion)
    VALUES ('NORMAL', 'Tarjeta prepago estándar');
GO
IF NOT EXISTS (SELECT 1 FROM dbo.IOT_NivelesTarjetaRecargable WHERE Nombre = 'VIP')
    INSERT INTO dbo.IOT_NivelesTarjetaRecargable (Nombre, Descripcion)
    VALUES ('VIP', 'Tarjeta prepago preferencial');
GO

-- 1.2 Tarjetas recargables
IF NOT EXISTS (SELECT 1 FROM sys.tables WHERE name = 'IOT_TarjetasRecargables')
BEGIN
    CREATE TABLE dbo.IOT_TarjetasRecargables (
        Id                     INT IDENTITY(1,1) PRIMARY KEY,
        CodigoTarjeta          NVARCHAR(50)   NOT NULL,
        IdCuenta               INT            NULL,   -- empresa; NULL = cliente individual
        NombreTitular          NVARCHAR(200)  NOT NULL,
        IdentificacionTitular  NVARCHAR(50)   NOT NULL,
        TelefonoTitular        NVARCHAR(30)   NOT NULL,
        IdNivel                INT            NOT NULL,
        Saldo                  DECIMAL(10,2)  NOT NULL DEFAULT 0,
        FechaVencimiento       DATE           NOT NULL,
        Activa                 BIT            NOT NULL DEFAULT 1,
        FechaCreacion          DATETIME       NOT NULL DEFAULT GETDATE(),
        FechaModificacion      DATETIME       NULL,
        IdOperadorCreo         INT            NULL,
        Observacion            NVARCHAR(500)  NULL,
        CONSTRAINT UQ_IOT_TarjetasRecargables_Codigo UNIQUE (CodigoTarjeta),
        CONSTRAINT FK_IOT_TarjetaRecargable_Cuenta  FOREIGN KEY (IdCuenta)
            REFERENCES dbo.IOT_Cuentas (Id),
        CONSTRAINT FK_IOT_TarjetaRecargable_Nivel   FOREIGN KEY (IdNivel)
            REFERENCES dbo.IOT_NivelesTarjetaRecargable (Id)
    );
    PRINT 'Tabla IOT_TarjetasRecargables creada';
END
GO

-- 1.3 Ledger de movimientos de saldo (auditoría + reporte de recargas)
IF NOT EXISTS (SELECT 1 FROM sys.tables WHERE name = 'IOT_MovimientosTarjeta')
BEGIN
    CREATE TABLE dbo.IOT_MovimientosTarjeta (
        Id              INT IDENTITY(1,1) PRIMARY KEY,
        IdTarjeta       INT            NOT NULL,
        TipoMovimiento  VARCHAR(15)    NOT NULL, -- RECARGA | DEBITO | AJUSTE | ANULACION
        Monto           DECIMAL(10,2)  NOT NULL,
        MetodoPago      INT            NULL,     -- solo RECARGA: 1=Efectivo, 2=Tarjeta
        SaldoAnterior   DECIMAL(10,2)  NOT NULL,
        SaldoNuevo      DECIMAL(10,2)  NOT NULL,
        IdVehiculo      INT            NULL,     -- ticket relacionado (DEBITO)
        IdOperador      INT            NULL,
        IdDispositivo   NVARCHAR(50)   NULL,
        Fecha           DATETIME       NOT NULL DEFAULT GETDATE(),
        Observacion     NVARCHAR(300)  NULL,
        CONSTRAINT FK_IOT_MovimientosTarjeta_Tarjeta FOREIGN KEY (IdTarjeta)
            REFERENCES dbo.IOT_TarjetasRecargables (Id)
    );
    PRINT 'Tabla IOT_MovimientosTarjeta creada';
END
GO

-- 1.4 Columna aditiva en IOT_Vehiculos: parte del pago saldada con tarjeta
IF NOT EXISTS (
    SELECT 1 FROM INFORMATION_SCHEMA.COLUMNS
    WHERE TABLE_NAME = 'IOT_Vehiculos' AND COLUMN_NAME = 'MontoDebitoTarjeta'
)
BEGIN
    ALTER TABLE dbo.IOT_Vehiculos ADD MontoDebitoTarjeta DECIMAL(10,2) NULL;
    PRINT 'Columna IOT_Vehiculos.MontoDebitoTarjeta agregada';
END
GO

-- ============================================================
-- 2. DATOS / CATÁLOGOS
-- ============================================================

-- 2.1 Tarifa 'TR' (seed con los precios de 'L'; el admin la edita por sitio)
IF NOT EXISTS (SELECT 1 FROM dbo.IOT_Tarifas WHERE strRateKey = 'TR')
BEGIN
    INSERT INTO dbo.IOT_Tarifas (
        TipoTarifa, PrecioPorHora, PrecioMinimo, Activa, strRateKey,
        Descripcion, PrecioMax, Precio1Hora, Precio2Horas, PrecioDiaCompleto,
        CobroIndefinido, TipoVehiculo
    )
    SELECT TOP 1
        'Tarjeta Recargable', PrecioPorHora, PrecioMinimo, 1, 'TR',
        'Cobro por tiempo con saldo de tarjeta',
        PrecioMax, Precio1Hora, Precio2Horas, PrecioDiaCompleto,
        CobroIndefinido, TipoVehiculo
    FROM dbo.IOT_Tarifas
    WHERE strRateKey = 'L' AND Activa = 1;
    PRINT 'Tarifa TR creada (copia de L)';
END
GO

-- 2.2 OperationType 4 = Tarjeta Recargable
--     (la IDENTITY es "Incrementa"; Id_Operacion es el código: 4)
IF NOT EXISTS (SELECT 1 FROM dbo.IOT_OperationType WHERE Id_Operacion = 4)
    INSERT INTO dbo.IOT_OperationType (Id_Operacion, Descripcion)
    VALUES (4, 'Pago con Tarjeta Recargable (saldo prepago)');
GO

-- 2.3 Tipos de log
IF NOT EXISTS (SELECT 1 FROM dbo.IOT_TiposLogs WHERE Nombre = 'TARJETA_RECARGA')
    INSERT INTO dbo.IOT_TiposLogs (Nombre, Descripcion, Activo, Prioridad)
    VALUES ('TARJETA_RECARGA', 'Recarga de saldo en tarjeta recargable', 1, 'MEDIA');
GO
IF NOT EXISTS (SELECT 1 FROM dbo.IOT_TiposLogs WHERE Nombre = 'TARJETA_DEBITO')
    INSERT INTO dbo.IOT_TiposLogs (Nombre, Descripcion, Activo, Prioridad)
    VALUES ('TARJETA_DEBITO', 'Débito de saldo por pago de ticket', 1, 'MEDIA');
GO
IF NOT EXISTS (SELECT 1 FROM dbo.IOT_TiposLogs WHERE Nombre = 'TARJETA_CATALOGO')
    INSERT INTO dbo.IOT_TiposLogs (Nombre, Descripcion, Activo, Prioridad)
    VALUES ('TARJETA_CATALOGO', 'Creación/edición de tarjeta recargable', 1, 'BAJA');
GO

-- ============================================================
-- 3. SPs — CATÁLOGO Y CRUD DE TARJETAS
-- ============================================================

-- 3.1 Listar niveles
CREATE OR ALTER PROCEDURE dbo.IOT_sp_ListarNivelesTarjeta
    @SoloActivos BIT = 1
AS
BEGIN
    SET NOCOUNT ON;
    SELECT Id, Nombre, Descripcion, Activa
    FROM dbo.IOT_NivelesTarjetaRecargable
    WHERE (@SoloActivos = 0 OR Activa = 1)
    ORDER BY Id;
END
GO

-- 3.2 Crear tarjeta recargable
--     @SaldoInicial > 0  → genera movimiento RECARGA (método @MetodoPago)
--     @SaldoInicial = 0  → tarjeta sin fondos hasta que se recargue
CREATE OR ALTER PROCEDURE dbo.IOT_sp_CrearTarjetaRecargable
    @CodigoTarjeta         NVARCHAR(50),
    @NombreTitular         NVARCHAR(200),
    @IdentificacionTitular NVARCHAR(50),
    @TelefonoTitular       NVARCHAR(30),
    @IdNivel               INT,
    @FechaVencimiento      DATE,
    @IdCuenta              INT            = NULL,
    @SaldoInicial          DECIMAL(10,2)  = 0,
    @MetodoPago            INT            = 1,    -- 1=Efectivo, 2=Tarjeta
    @IdOperador            INT            = NULL,
    @IdDispositivo         NVARCHAR(50)   = NULL,
    @Observacion           NVARCHAR(500)  = NULL
AS
BEGIN
    SET NOCOUNT ON;

    IF @CodigoTarjeta IS NULL OR LTRIM(RTRIM(@CodigoTarjeta)) = ''
    BEGIN
        SELECT 0 AS Exitoso, 'El código de tarjeta es obligatorio' AS Mensaje,
               NULL AS Id, NULL AS CodigoTarjeta, NULL AS Saldo;
        RETURN;
    END
    IF @NombreTitular IS NULL OR LTRIM(RTRIM(@NombreTitular)) = ''
       OR @IdentificacionTitular IS NULL OR LTRIM(RTRIM(@IdentificacionTitular)) = ''
       OR @TelefonoTitular IS NULL OR LTRIM(RTRIM(@TelefonoTitular)) = ''
    BEGIN
        SELECT 0 AS Exitoso, 'Nombre, identificación y teléfono del titular son obligatorios' AS Mensaje,
               NULL AS Id, NULL AS CodigoTarjeta, NULL AS Saldo;
        RETURN;
    END
    IF @FechaVencimiento IS NULL
    BEGIN
        SELECT 0 AS Exitoso, 'La fecha de vencimiento es obligatoria' AS Mensaje,
               NULL AS Id, NULL AS CodigoTarjeta, NULL AS Saldo;
        RETURN;
    END
    IF @SaldoInicial < 0
    BEGIN
        SELECT 0 AS Exitoso, 'El saldo inicial no puede ser negativo' AS Mensaje,
               NULL AS Id, NULL AS CodigoTarjeta, NULL AS Saldo;
        RETURN;
    END
    IF @MetodoPago NOT IN (1, 2)
    BEGIN
        SELECT 0 AS Exitoso, 'Método de pago inválido (1=Efectivo, 2=Tarjeta)' AS Mensaje,
               NULL AS Id, NULL AS CodigoTarjeta, NULL AS Saldo;
        RETURN;
    END
    IF EXISTS (SELECT 1 FROM dbo.IOT_TarjetasRecargables WHERE CodigoTarjeta = @CodigoTarjeta)
    BEGIN
        SELECT 0 AS Exitoso, 'Ya existe una tarjeta recargable con ese código' AS Mensaje,
               NULL AS Id, NULL AS CodigoTarjeta, NULL AS Saldo;
        RETURN;
    END
    IF NOT EXISTS (SELECT 1 FROM dbo.IOT_NivelesTarjetaRecargable WHERE Id = @IdNivel AND Activa = 1)
    BEGIN
        SELECT 0 AS Exitoso, 'El nivel de tarjeta no existe o está inactivo' AS Mensaje,
               NULL AS Id, NULL AS CodigoTarjeta, NULL AS Saldo;
        RETURN;
    END
    IF @IdCuenta IS NOT NULL
       AND NOT EXISTS (SELECT 1 FROM dbo.IOT_Cuentas WHERE Id = @IdCuenta)
    BEGIN
        SELECT 0 AS Exitoso, 'La cuenta indicada no existe' AS Mensaje,
               NULL AS Id, NULL AS CodigoTarjeta, NULL AS Saldo;
        RETURN;
    END

    BEGIN TRANSACTION;
    BEGIN TRY
        INSERT INTO dbo.IOT_TarjetasRecargables (
            CodigoTarjeta, IdCuenta, NombreTitular, IdentificacionTitular,
            TelefonoTitular, IdNivel, Saldo, FechaVencimiento,
            Activa, IdOperadorCreo, Observacion
        )
        VALUES (
            @CodigoTarjeta, @IdCuenta, @NombreTitular, @IdentificacionTitular,
            @TelefonoTitular, @IdNivel, @SaldoInicial, @FechaVencimiento,
            1, @IdOperador, @Observacion
        );

        DECLARE @Id INT = SCOPE_IDENTITY();

        IF @SaldoInicial > 0
            INSERT INTO dbo.IOT_MovimientosTarjeta (
                IdTarjeta, TipoMovimiento, Monto, MetodoPago,
                SaldoAnterior, SaldoNuevo, IdOperador, IdDispositivo, Observacion
            )
            VALUES (
                @Id, 'RECARGA', @SaldoInicial, @MetodoPago,
                0, @SaldoInicial, @IdOperador, @IdDispositivo, 'Saldo inicial al crear tarjeta'
            );

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        ROLLBACK TRANSACTION;
        SELECT 0 AS Exitoso, ERROR_MESSAGE() AS Mensaje,
               NULL AS Id, NULL AS CodigoTarjeta, NULL AS Saldo;
        RETURN;
    END CATCH

    -- Log de catálogo
    DECLARE @IdTipoLog INT = (SELECT Id FROM dbo.IOT_TiposLogs WHERE Nombre = 'TARJETA_CATALOGO' AND Activo = 1);
    DECLARE @DatosLog NVARCHAR(255) = 'Tarjeta recargable creada: ' + @CodigoTarjeta
        + ' (saldo inicial $' + CAST(@SaldoInicial AS VARCHAR(20)) + ')';
    IF @IdTipoLog IS NOT NULL
        EXEC dbo.IOT_sp_RegistroLog
            @IdTipoLog        = @IdTipoLog,
            @Placa            = @CodigoTarjeta,
            @IdDispositivo    = @IdDispositivo,
            @DatosAdicionales = @DatosLog;

    SELECT 1 AS Exitoso, 'Tarjeta creada correctamente' AS Mensaje,
           @Id AS Id, @CodigoTarjeta AS CodigoTarjeta, @SaldoInicial AS Saldo;
END
GO

-- 3.3 Listar tarjetas (con cuenta, nivel, sesión activa si la hay)
CREATE OR ALTER PROCEDURE dbo.IOT_sp_ListarTarjetasRecargables
    @SoloActivas BIT          = 0,
    @Busqueda    NVARCHAR(100) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    SELECT
        t.Id,
        t.CodigoTarjeta,
        t.NombreTitular,
        t.IdentificacionTitular,
        t.TelefonoTitular,
        t.IdCuenta,
        c.Nombre             AS NombreCuenta,
        t.IdNivel,
        n.Nombre             AS Nivel,
        t.Saldo,
        t.FechaVencimiento,
        t.Activa,
        t.FechaCreacion,
        t.Observacion,
        CASE WHEN v.Id IS NOT NULL THEN 1 ELSE 0 END AS DentroAhora
    FROM dbo.IOT_TarjetasRecargables t
    LEFT JOIN dbo.IOT_Cuentas                c ON c.Id = t.IdCuenta
    LEFT JOIN dbo.IOT_NivelesTarjetaRecargable n ON n.Id = t.IdNivel
    LEFT JOIN dbo.IOT_Vehiculos              v ON v.Placa = t.CodigoTarjeta AND v.Estado = 'DENTRO'
    WHERE (@SoloActivas = 0 OR t.Activa = 1)
      AND (@Busqueda IS NULL OR @Busqueda = ''
           OR t.CodigoTarjeta         LIKE '%' + @Busqueda + '%'
           OR t.NombreTitular        LIKE '%' + @Busqueda + '%'
           OR t.IdentificacionTitular LIKE '%' + @Busqueda + '%'
           OR c.Nombre               LIKE '%' + @Busqueda + '%')
    ORDER BY t.Id DESC;
END
GO

-- 3.4 Detalle de una tarjeta por código
CREATE OR ALTER PROCEDURE dbo.IOT_sp_ObtenerTarjetaRecargable
    @CodigoTarjeta NVARCHAR(50)
AS
BEGIN
    SET NOCOUNT ON;
    SELECT
        t.Id,
        t.CodigoTarjeta,
        t.NombreTitular,
        t.IdentificacionTitular,
        t.TelefonoTitular,
        t.IdCuenta,
        c.Nombre             AS NombreCuenta,
        t.IdNivel,
        n.Nombre             AS Nivel,
        t.Saldo,
        t.FechaVencimiento,
        t.Activa,
        t.FechaCreacion,
        t.FechaModificacion,
        t.Observacion,
        CASE WHEN v.Id IS NOT NULL THEN 1 ELSE 0 END AS DentroAhora,
        v.FechaEntrada       AS FechaEntradaDentro
    FROM dbo.IOT_TarjetasRecargables t
    LEFT JOIN dbo.IOT_Cuentas                c ON c.Id = t.IdCuenta
    LEFT JOIN dbo.IOT_NivelesTarjetaRecargable n ON n.Id = t.IdNivel
    LEFT JOIN dbo.IOT_Vehiculos              v ON v.Placa = t.CodigoTarjeta AND v.Estado = 'DENTRO'
    WHERE t.CodigoTarjeta = @CodigoTarjeta;
END
GO

-- 3.5 Actualizar datos de la tarjeta (no toca el saldo — eso es Recargar/Ajuste)
CREATE OR ALTER PROCEDURE dbo.IOT_sp_ActualizarTarjetaRecargable
    @Id                    INT,
    @NombreTitular         NVARCHAR(200) = NULL,
    @IdentificacionTitular NVARCHAR(50)  = NULL,
    @TelefonoTitular       NVARCHAR(30)  = NULL,
    @IdCuenta              INT           = NULL,
    @IdNivel               INT           = NULL,
    @FechaVencimiento      DATE          = NULL,
    @Observacion           NVARCHAR(500) = NULL,
    @IdOperador            INT           = NULL,
    @IdDispositivo         NVARCHAR(50)  = 'WEB'
AS
BEGIN
    SET NOCOUNT ON;

    IF NOT EXISTS (SELECT 1 FROM dbo.IOT_TarjetasRecargables WHERE Id = @Id)
    BEGIN
        SELECT 0 AS Exitoso, 'La tarjeta no existe' AS Mensaje;
        RETURN;
    END
    IF @IdNivel IS NOT NULL
       AND NOT EXISTS (SELECT 1 FROM dbo.IOT_NivelesTarjetaRecargable WHERE Id = @IdNivel AND Activa = 1)
    BEGIN
        SELECT 0 AS Exitoso, 'El nivel de tarjeta no existe o está inactivo' AS Mensaje;
        RETURN;
    END
    IF @IdCuenta IS NOT NULL
       AND NOT EXISTS (SELECT 1 FROM dbo.IOT_Cuentas WHERE Id = @IdCuenta)
    BEGIN
        SELECT 0 AS Exitoso, 'La cuenta indicada no existe' AS Mensaje;
        RETURN;
    END

    UPDATE dbo.IOT_TarjetasRecargables
    SET NombreTitular         = ISNULL(@NombreTitular, NombreTitular),
        IdentificacionTitular = ISNULL(@IdentificacionTitular, IdentificacionTitular),
        TelefonoTitular       = ISNULL(@TelefonoTitular, TelefonoTitular),
        IdCuenta              = ISNULL(@IdCuenta, IdCuenta),
        IdNivel               = ISNULL(@IdNivel, IdNivel),
        FechaVencimiento      = ISNULL(@FechaVencimiento, FechaVencimiento),
        Observacion           = ISNULL(@Observacion, Observacion),
        FechaModificacion     = GETDATE()
    WHERE Id = @Id;

    DECLARE @CodigoTarjeta NVARCHAR(50) =
        (SELECT CodigoTarjeta FROM dbo.IOT_TarjetasRecargables WHERE Id = @Id);

    DECLARE @IdTipoLog INT = (SELECT Id FROM dbo.IOT_TiposLogs WHERE Nombre = 'TARJETA_CATALOGO' AND Activo = 1);
    DECLARE @DatosLog NVARCHAR(255) = 'Tarjeta recargable actualizada: ' + @CodigoTarjeta;
    IF @IdTipoLog IS NOT NULL
        EXEC dbo.IOT_sp_RegistroLog
            @IdTipoLog        = @IdTipoLog,
            @Placa            = @CodigoTarjeta,
            @IdDispositivo    = @IdDispositivo,
            @DatosAdicionales = @DatosLog;

    SELECT 1 AS Exitoso, 'Tarjeta actualizada correctamente' AS Mensaje;
END
GO

-- 3.6 Activar / desactivar tarjeta
CREATE OR ALTER PROCEDURE dbo.IOT_sp_CambiarEstadoTarjetaRecargable
    @Id            INT,
    @Activa        BIT,
    @IdDispositivo NVARCHAR(50) = 'WEB'
AS
BEGIN
    SET NOCOUNT ON;

    IF NOT EXISTS (SELECT 1 FROM dbo.IOT_TarjetasRecargables WHERE Id = @Id)
    BEGIN
        SELECT 0 AS Exitoso, 'La tarjeta no existe' AS Mensaje;
        RETURN;
    END

    UPDATE dbo.IOT_TarjetasRecargables
    SET Activa = @Activa, FechaModificacion = GETDATE()
    WHERE Id = @Id;

    DECLARE @CodigoTarjeta NVARCHAR(50) =
        (SELECT CodigoTarjeta FROM dbo.IOT_TarjetasRecargables WHERE Id = @Id);

    DECLARE @IdTipoLog INT = (SELECT Id FROM dbo.IOT_TiposLogs WHERE Nombre = 'TARJETA_CATALOGO' AND Activo = 1);
    DECLARE @DatosLog NVARCHAR(255) = 'Tarjeta recargable '
        + CASE WHEN @Activa = 1 THEN 'activada' ELSE 'desactivada' END + ': ' + @CodigoTarjeta;
    IF @IdTipoLog IS NOT NULL
        EXEC dbo.IOT_sp_RegistroLog
            @IdTipoLog        = @IdTipoLog,
            @Placa            = @CodigoTarjeta,
            @IdDispositivo    = @IdDispositivo,
            @DatosAdicionales = @DatosLog;

    SELECT 1 AS Exitoso,
           CASE WHEN @Activa = 1 THEN 'Tarjeta activada' ELSE 'Tarjeta desactivada' END AS Mensaje;
END
GO

-- ============================================================
-- 4. SPs — SALDO: RECARGA / CONSULTA / MOVIMIENTOS
-- ============================================================

-- 4.1 Recargar saldo (efectivo o tarjeta — queda reportado con MetodoPago)
CREATE OR ALTER PROCEDURE dbo.IOT_sp_RecargarTarjeta
    @CodigoTarjeta NVARCHAR(50),
    @Monto         DECIMAL(10,2),
    @MetodoPago    INT          = 1,   -- 1=Efectivo, 2=Tarjeta
    @IdOperador    INT          = NULL,
    @IdDispositivo NVARCHAR(50) = NULL
AS
BEGIN
    SET NOCOUNT ON;

    IF @Monto IS NULL OR @Monto <= 0
    BEGIN
        SELECT 0 AS Exitoso, 'El monto a recargar debe ser mayor a $0.00' AS Mensaje,
               NULL AS SaldoAnterior, NULL AS SaldoNuevo;
        RETURN;
    END
    IF @MetodoPago NOT IN (1, 2)
    BEGIN
        SELECT 0 AS Exitoso, 'Método de pago inválido (1=Efectivo, 2=Tarjeta)' AS Mensaje,
               NULL AS SaldoAnterior, NULL AS SaldoNuevo;
        RETURN;
    END

    DECLARE @IdTarjeta INT, @SaldoAnterior DECIMAL(10,2), @Activa BIT,
            @Vencimiento DATE, @CuentaActiva BIT;

    SELECT @IdTarjeta = t.Id, @SaldoAnterior = t.Saldo, @Activa = t.Activa,
           @Vencimiento = t.FechaVencimiento, @CuentaActiva = ISNULL(c.Activa, 1)
    FROM dbo.IOT_TarjetasRecargables t
    LEFT JOIN dbo.IOT_Cuentas c ON c.Id = t.IdCuenta
    WHERE t.CodigoTarjeta = @CodigoTarjeta;

    IF @IdTarjeta IS NULL
    BEGIN
        SELECT 0 AS Exitoso, 'La tarjeta recargable no existe' AS Mensaje,
               NULL AS SaldoAnterior, NULL AS SaldoNuevo;
        RETURN;
    END
    IF @Activa = 0
    BEGIN
        SELECT 0 AS Exitoso, 'La tarjeta está inactiva' AS Mensaje,
               NULL AS SaldoAnterior, NULL AS SaldoNuevo;
        RETURN;
    END
    IF @CuentaActiva = 0
    BEGIN
        SELECT 0 AS Exitoso, 'La cuenta de la tarjeta está inactiva' AS Mensaje,
               NULL AS SaldoAnterior, NULL AS SaldoNuevo;
        RETURN;
    END
    IF @Vencimiento < CAST(GETDATE() AS DATE)
    BEGIN
        SELECT 0 AS Exitoso, 'La tarjeta está vencida — actualice la vigencia antes de recargar' AS Mensaje,
               NULL AS SaldoAnterior, NULL AS SaldoNuevo;
        RETURN;
    END

    BEGIN TRANSACTION;
    BEGIN TRY
        UPDATE dbo.IOT_TarjetasRecargables
        SET Saldo = Saldo + @Monto, FechaModificacion = GETDATE()
        WHERE Id = @IdTarjeta;

        DECLARE @SaldoNuevo DECIMAL(10,2) = @SaldoAnterior + @Monto;

        INSERT INTO dbo.IOT_MovimientosTarjeta (
            IdTarjeta, TipoMovimiento, Monto, MetodoPago,
            SaldoAnterior, SaldoNuevo, IdOperador, IdDispositivo, Observacion
        )
        VALUES (
            @IdTarjeta, 'RECARGA', @Monto, @MetodoPago,
            @SaldoAnterior, @SaldoNuevo, @IdOperador, @IdDispositivo,
            'Recarga ' + CASE WHEN @MetodoPago = 1 THEN 'en efectivo' ELSE 'con tarjeta' END
        );

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        ROLLBACK TRANSACTION;
        SELECT 0 AS Exitoso, ERROR_MESSAGE() AS Mensaje,
               NULL AS SaldoAnterior, NULL AS SaldoNuevo;
        RETURN;
    END CATCH

    -- Log
    DECLARE @IdTipoLog INT = (SELECT Id FROM dbo.IOT_TiposLogs WHERE Nombre = 'TARJETA_RECARGA' AND Activo = 1);
    DECLARE @DatosLog NVARCHAR(255) = 'Recarga $' + CAST(@Monto AS VARCHAR(20))
        + ' ' + CASE WHEN @MetodoPago = 1 THEN 'efectivo' ELSE 'tarjeta' END
        + ' en ' + @CodigoTarjeta + ' — saldo $' + CAST(@SaldoNuevo AS VARCHAR(20));
    IF @IdTipoLog IS NOT NULL
        EXEC dbo.IOT_sp_RegistroLog
            @IdTipoLog        = @IdTipoLog,
            @Placa            = @CodigoTarjeta,
            @IdDispositivo    = @IdDispositivo,
            @DatosAdicionales = @DatosLog;

    SELECT 1 AS Exitoso,
           'Recarga aplicada — nuevo saldo: $' + CAST(@SaldoNuevo AS VARCHAR(20)) AS Mensaje,
           @SaldoAnterior AS SaldoAnterior, @SaldoNuevo AS SaldoNuevo;
END
GO

-- 4.2 Consultar saldo de una tarjeta (para estaciones de pago)
CREATE OR ALTER PROCEDURE dbo.IOT_sp_ConsultarSaldoTarjeta
    @CodigoTarjeta NVARCHAR(50)
AS
BEGIN
    SET NOCOUNT ON;
    SELECT
        t.Id, t.CodigoTarjeta, t.NombreTitular, n.Nombre AS Nivel,
        t.Saldo, t.FechaVencimiento, t.Activa,
        CASE WHEN CAST(GETDATE() AS DATE) > t.FechaVencimiento THEN 1 ELSE 0 END AS Vencida,
        CASE WHEN v.Id IS NOT NULL THEN 1 ELSE 0 END AS DentroAhora
    FROM dbo.IOT_TarjetasRecargables t
    LEFT JOIN dbo.IOT_NivelesTarjetaRecargable n ON n.Id = t.IdNivel
    LEFT JOIN dbo.IOT_Vehiculos v ON v.Placa = t.CodigoTarjeta AND v.Estado = 'DENTRO'
    WHERE t.CodigoTarjeta = @CodigoTarjeta;
END
GO

-- 4.3 Movimientos de una tarjeta (o globales si @CodigoTarjeta es NULL)
CREATE OR ALTER PROCEDURE dbo.IOT_sp_ListarMovimientosTarjeta
    @CodigoTarjeta NVARCHAR(50)  = NULL,
    @FechaInicio   DATE          = NULL,
    @FechaFin      DATE          = NULL,
    @Top           INT           = 200
AS
BEGIN
    SET NOCOUNT ON;
    SELECT TOP (@Top)
        m.Id,
        t.CodigoTarjeta,
        t.NombreTitular,
        m.TipoMovimiento,
        m.Monto,
        m.MetodoPago,
        CASE m.MetodoPago WHEN 1 THEN 'Efectivo' WHEN 2 THEN 'Tarjeta' ELSE '—' END AS MetodoPagoNombre,
        m.SaldoAnterior,
        m.SaldoNuevo,
        m.IdVehiculo,
        v.Placa          AS PlacaTicket,
        m.IdOperador,
        o.Nombre + ' ' + o.Apellido AS NombreOperador,
        m.IdDispositivo,
        m.Fecha,
        m.Observacion
    FROM dbo.IOT_MovimientosTarjeta m
    INNER JOIN dbo.IOT_TarjetasRecargables t ON t.Id = m.IdTarjeta
    LEFT JOIN  dbo.IOT_Vehiculos v ON v.Id = m.IdVehiculo
    LEFT JOIN  dbo.IOT_Operadores o ON o.Id = m.IdOperador
    WHERE (@CodigoTarjeta IS NULL OR t.CodigoTarjeta = @CodigoTarjeta)
      AND (@FechaInicio IS NULL OR CAST(m.Fecha AS DATE) >= @FechaInicio)
      AND (@FechaFin    IS NULL OR CAST(m.Fecha AS DATE) <= @FechaFin)
    ORDER BY m.Id DESC;
END
GO

-- ============================================================
-- 5. SPs — ENTRADA / VALIDACIÓN (barrera)
-- ============================================================

-- 5.1 Validar tarjeta recargable antes de registrar entrada.
--     Orden: existe → activa → cuenta activa → vigencia → no DENTRO.
--     El saldo NO bloquea la entrada (se avisa en el pago).
CREATE OR ALTER PROCEDURE dbo.IOT_sp_ValidarTarjetaRecargable
    @CodigoTarjeta NVARCHAR(50)
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @IdTarjeta INT, @TarjetaActiva BIT, @CuentaActiva BIT,
            @Vencimiento DATE, @Saldo DECIMAL(10,2),
            @NombreTitular NVARCHAR(200), @NombreCuenta NVARCHAR(150),
            @NivelNombre NVARCHAR(50);

    SELECT
        @IdTarjeta     = t.Id,
        @TarjetaActiva = t.Activa,
        @Vencimiento   = t.FechaVencimiento,
        @Saldo         = t.Saldo,
        @NombreTitular = t.NombreTitular,
        @CuentaActiva  = ISNULL(c.Activa, 1),
        @NombreCuenta  = c.Nombre,
        @NivelNombre   = n.Nombre
    FROM dbo.IOT_TarjetasRecargables t
    LEFT JOIN dbo.IOT_Cuentas                c ON c.Id = t.IdCuenta
    LEFT JOIN dbo.IOT_NivelesTarjetaRecargable n ON n.Id = t.IdNivel
    WHERE t.CodigoTarjeta = @CodigoTarjeta;

    IF @IdTarjeta IS NULL
    BEGIN
        SELECT 0 AS Exitoso, 'TARJETA_NO_EXISTE' AS MotivoRechazo,
               NULL AS NombreTitular, NULL AS NombreCuenta, NULL AS Nivel,
               NULL AS Saldo;
        RETURN;
    END
    IF @TarjetaActiva = 0
    BEGIN
        SELECT 0 AS Exitoso, 'TARJETA_INACTIVA' AS MotivoRechazo,
               @NombreTitular AS NombreTitular, @NombreCuenta AS NombreCuenta,
               @NivelNombre AS Nivel, @Saldo AS Saldo;
        RETURN;
    END
    IF @CuentaActiva = 0
    BEGIN
        SELECT 0 AS Exitoso, 'CUENTA_INACTIVA' AS MotivoRechazo,
               @NombreTitular AS NombreTitular, @NombreCuenta AS NombreCuenta,
               @NivelNombre AS Nivel, @Saldo AS Saldo;
        RETURN;
    END
    IF @Vencimiento < CAST(GETDATE() AS DATE)
    BEGIN
        SELECT 0 AS Exitoso, 'VIGENCIA_EXPIRADA' AS MotivoRechazo,
               @NombreTitular AS NombreTitular, @NombreCuenta AS NombreCuenta,
               @NivelNombre AS Nivel, @Saldo AS Saldo;
        RETURN;
    END
    IF EXISTS (SELECT 1 FROM dbo.IOT_Vehiculos WHERE Placa = @CodigoTarjeta AND Estado = 'DENTRO')
    BEGIN
        SELECT 0 AS Exitoso, 'YA_DENTRO' AS MotivoRechazo,
               @NombreTitular AS NombreTitular, @NombreCuenta AS NombreCuenta,
               @NivelNombre AS Nivel, @Saldo AS Saldo;
        RETURN;
    END

    -- Aprobada (saldo informativo — puede ser 0)
    SELECT 1 AS Exitoso, NULL AS MotivoRechazo,
           @NombreTitular AS NombreTitular, @NombreCuenta AS NombreCuenta,
           @NivelNombre AS Nivel, @Saldo AS Saldo;
END
GO

-- ============================================================
-- 6. SP — PAGAR CUALQUIER TICKET CON TARJETA RECARGABLE
--    TODO-o-NADA: el saldo debe cubrir el total del ticket.
--    @CodigoTarjeta NULL → para tickets TR usa la placa (=código).
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.IOT_sp_PagarConTarjetaRecargable
    @Placa         NVARCHAR(50),
    @CodigoTarjeta NVARCHAR(50) = NULL,
    @IdPayDevice   INT          = NULL,
    @IdOperador    INT          = NULL
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @IdVehiculo INT, @YaPagado BIT, @strRateKey VARCHAR(10);

    SELECT @IdVehiculo = Id,
           @YaPagado   = ISNULL(bitPaid, 0),
           @strRateKey = ISNULL(strRateKey, 'L')
    FROM dbo.IOT_Vehiculos
    WHERE Placa = @Placa AND Estado = 'DENTRO';

    IF @IdVehiculo IS NULL
    BEGIN
        SELECT 0 AS Exitoso, 'No se encontró el vehículo en el parqueo' AS Mensaje,
               NULL AS IdVehiculo, NULL AS MontoCobrado, NULL AS SaldoRestante, NULL AS FechaPago;
        RETURN;
    END
    IF @YaPagado = 1
    BEGIN
        SELECT 0 AS Exitoso, 'El vehículo ya tiene un pago registrado' AS Mensaje,
               @IdVehiculo AS IdVehiculo, NULL AS MontoCobrado, NULL AS SaldoRestante, NULL AS FechaPago;
        RETURN;
    END

    -- Resolver la tarjeta: la indicada o la del ticket TR (placa=código)
    DECLARE @Codigo NVARCHAR(50) =
        COALESCE(NULLIF(LTRIM(RTRIM(@CodigoTarjeta)), ''),
                 CASE WHEN @strRateKey = 'TR' THEN @Placa END);

    IF @Codigo IS NULL
    BEGIN
        SELECT 0 AS Exitoso, 'Debe indicar el código de la tarjeta recargable' AS Mensaje,
               @IdVehiculo AS IdVehiculo, NULL AS MontoCobrado, NULL AS SaldoRestante, NULL AS FechaPago;
        RETURN;
    END

    -- Total real del ticket (motor compartido CalcularMonto)
    DECLARE @Total DECIMAL(10,2);
    CREATE TABLE #Calc (
        TiempoTotalMinutos INT, TiempoCobrableMinutos INT,
        MontoCalculado DECIMAL(10,2), PrecioPorHora DECIMAL(10,2),
        PrecioMinimo DECIMAL(10,2), YaPago BIT, EstadoCobro VARCHAR(30),
        Descuento VARCHAR(10), TipoDescuento VARCHAR(20), ValorDescuento DECIMAL(10,2),
        MontoSinDescuento DECIMAL(10,2), SaldoTarjeta DECIMAL(10,2),
        MontoDebitar DECIMAL(10,2), MontoEnCaja DECIMAL(10,2),
        FondosSuficientes BIT, MensajeTarjeta NVARCHAR(200)
    );
    INSERT INTO #Calc EXEC dbo.IOT_sp_CalcularMonto @Placa;

    SELECT TOP 1 @Total =
        CASE WHEN @strRateKey = 'TR' THEN ISNULL(MontoEnCaja,0) + ISNULL(MontoDebitar,0)
             ELSE MontoCalculado END
    FROM #Calc;

    IF @Total IS NULL OR @Total < 0
    BEGIN
        SELECT 0 AS Exitoso, 'No se pudo calcular el monto del ticket' AS Mensaje,
               @IdVehiculo AS IdVehiculo, NULL AS MontoCobrado, NULL AS SaldoRestante, NULL AS FechaPago;
        RETURN;
    END

    -- Validar la tarjeta
    DECLARE @IdTarjeta INT, @Saldo DECIMAL(10,2), @Activa BIT,
            @Vencimiento DATE, @CuentaActiva BIT;

    SELECT @IdTarjeta = t.Id, @Saldo = t.Saldo, @Activa = t.Activa,
           @Vencimiento = t.FechaVencimiento, @CuentaActiva = ISNULL(c.Activa, 1)
    FROM dbo.IOT_TarjetasRecargables t
    LEFT JOIN dbo.IOT_Cuentas c ON c.Id = t.IdCuenta
    WHERE t.CodigoTarjeta = @Codigo;

    IF @IdTarjeta IS NULL
    BEGIN
        SELECT 0 AS Exitoso, 'La tarjeta recargable no existe' AS Mensaje,
               @IdVehiculo AS IdVehiculo, NULL AS MontoCobrado, NULL AS SaldoRestante, NULL AS FechaPago;
        RETURN;
    END
    IF @Activa = 0
    BEGIN
        SELECT 0 AS Exitoso, 'La tarjeta está inactiva' AS Mensaje,
               @IdVehiculo AS IdVehiculo, NULL AS MontoCobrado, NULL AS SaldoRestante, NULL AS FechaPago;
        RETURN;
    END
    IF @CuentaActiva = 0
    BEGIN
        SELECT 0 AS Exitoso, 'La cuenta de la tarjeta está inactiva' AS Mensaje,
               @IdVehiculo AS IdVehiculo, NULL AS MontoCobrado, NULL AS SaldoRestante, NULL AS FechaPago;
        RETURN;
    END
    IF @Vencimiento < CAST(GETDATE() AS DATE)
    BEGIN
        SELECT 0 AS Exitoso, 'La tarjeta está vencida' AS Mensaje,
               @IdVehiculo AS IdVehiculo, NULL AS MontoCobrado, @Saldo AS SaldoRestante, NULL AS FechaPago;
        RETURN;
    END
    IF @Saldo < @Total
    BEGIN
        SELECT 0 AS Exitoso,
               'Fondos insuficientes: saldo $' + CAST(@Saldo AS VARCHAR(20))
               + ' / requerido $' + CAST(@Total AS VARCHAR(20)) + ' — recargue la tarjeta' AS Mensaje,
               @IdVehiculo AS IdVehiculo, NULL AS MontoCobrado, @Saldo AS SaldoRestante, NULL AS FechaPago;
        RETURN;
    END

    BEGIN TRANSACTION;
    BEGIN TRY
        -- Débito con guard de saldo (concurrencia segura)
        UPDATE dbo.IOT_TarjetasRecargables
        SET Saldo = Saldo - @Total, FechaModificacion = GETDATE()
        WHERE Id = @IdTarjeta AND Saldo >= @Total;

        IF @@ROWCOUNT = 0
        BEGIN
            ROLLBACK TRANSACTION;
            SELECT 0 AS Exitoso, 'El saldo cambió durante la operación — vuelva a intentar' AS Mensaje,
                   @IdVehiculo AS IdVehiculo, NULL AS MontoCobrado, @Saldo AS SaldoRestante, NULL AS FechaPago;
            RETURN;
        END

        DECLARE @SaldoNuevo DECIMAL(10,2) = @Saldo - @Total;

        INSERT INTO dbo.IOT_MovimientosTarjeta (
            IdTarjeta, TipoMovimiento, Monto, MetodoPago,
            SaldoAnterior, SaldoNuevo, IdVehiculo, IdOperador, IdDispositivo, Observacion
        )
        VALUES (
            @IdTarjeta, 'DEBITO', @Total, NULL,
            @Saldo, @SaldoNuevo, @IdVehiculo, @IdOperador, @IdPayDevice,
            'Pago de ticket ' + @Placa
        );

        UPDATE dbo.IOT_Vehiculos
        SET bitPaid = 1, Monto = @Total, FechaPago = GETDATE(),
            IdPayDevice = @IdPayDevice, OperationType = 4,
            MontoDebitoTarjeta = @Total
        WHERE Id = @IdVehiculo;

        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        ROLLBACK TRANSACTION;
        SELECT 0 AS Exitoso, ERROR_MESSAGE() AS Mensaje,
               @IdVehiculo AS IdVehiculo, NULL AS MontoCobrado, NULL AS SaldoRestante, NULL AS FechaPago;
        RETURN;
    END CATCH

    -- Log
    DECLARE @IdTipoLog INT = (SELECT Id FROM dbo.IOT_TiposLogs WHERE Nombre = 'TARJETA_DEBITO' AND Activo = 1);
    DECLARE @IdDisp    NVARCHAR(50) = CAST(@IdPayDevice AS NVARCHAR(50));
    DECLARE @DatosLog NVARCHAR(255) = 'Débito $' + CAST(@Total AS VARCHAR(20))
        + ' de ' + @Codigo + ' en ticket ' + @Placa + ' — saldo $' + CAST(@SaldoNuevo AS VARCHAR(20));
    IF @IdTipoLog IS NOT NULL
        EXEC dbo.IOT_sp_RegistroLog
            @IdTipoLog        = @IdTipoLog,
            @Placa            = @Placa,
            @IdDispositivo    = @IdDisp,
            @DatosAdicionales = @DatosLog;

    SELECT 1 AS Exitoso,
           'Pagado $' + CAST(@Total AS VARCHAR(20)) + ' con tarjeta ' + @Codigo
           + ' (saldo restante $' + CAST(@SaldoNuevo AS VARCHAR(20)) + ')' AS Mensaje,
           @IdVehiculo AS IdVehiculo, @Total AS MontoCobrado,
           @SaldoNuevo AS SaldoRestante, GETDATE() AS FechaPago;
END
GO

-- ============================================================
-- 7. ALTER — IOT_sp_RegistrarEntrada
--    ÚNICO cambio: 'TR' se agrega a los strRateKey válidos.
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.IOT_sp_RegistrarEntrada
    @Placa        NVARCHAR(50),
    @Usuario      NVARCHAR(100),
    @IdOperador   INT,
    @IdDispositivo NVARCHAR(50),
    @strRateKey   VARCHAR(10) = 'L'  -- L/M/P/T/TR
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Id             INT;
    DECLARE @NombreOperador NVARCHAR(200);
    DECLARE @CodigoBarras   VARCHAR(50);
    DECLARE @IdEntryDevice  INT;

    BEGIN TRANSACTION;

    BEGIN TRY
        -- Valores válidos: L, M, P, T + TR (tarjeta recargable)
        IF @strRateKey NOT IN ('L', 'M', 'P', 'T', 'TR')
        BEGIN
            SET @strRateKey = 'L';
        END

        EXEC IOT_sp_GenerarCodigoBarras
            @IdDispositivo = @IdDispositivo,
            @CodigoBarras  = @CodigoBarras OUTPUT;

        SELECT TOP 1 @IdEntryDevice = ISNULL(IdEntryDevice, 1)
        FROM IOT_Dispositivos
        WHERE IdDispositivo = @IdDispositivo;

        IF @IdEntryDevice IS NULL SET @IdEntryDevice = 1;

        SELECT @NombreOperador = CONCAT(Nombre, ' ', Apellido)
        FROM dbo.IOT_Operadores
        WHERE Id = @IdOperador;

        IF @NombreOperador IS NULL OR @NombreOperador = ''
            SET @NombreOperador = @Usuario;

        INSERT INTO dbo.IOT_Vehiculos (
            Placa, CodigoBarras, FechaEntrada, Estado, UsuarioRegistro,
            IdOperador, NombreOperador, IdDispositivoEntrada, IdEntryDevice,
            strRateKey, bitEntry, bitCopy
        )
        VALUES (
            @Placa, @CodigoBarras, GETDATE(), 'DENTRO', @Usuario,
            @IdOperador, @NombreOperador, @IdDispositivo, @IdEntryDevice,
            @strRateKey, 1, 0
        );

        SET @Id = SCOPE_IDENTITY();

        EXEC dbo.IOT_sp_RegistroLog
            @IdTipoLog     = 1,
            @Placa         = @Placa,
            @IdDispositivo = @IdDispositivo;

        COMMIT TRANSACTION;

        SELECT @Id AS Id, @CodigoBarras AS CodigoBarras;

    END TRY
    BEGIN CATCH
        ROLLBACK TRANSACTION;
        SELECT NULL AS Id, NULL AS CodigoBarras;
    END CATCH
END
GO

-- ============================================================
-- 8. ALTER — IOT_sp_AplicarDescuento
--    ÚNICO cambio: tickets 'TR' no admiten descuento de catálogo
--    (el saldo de la tarjeta ya es su beneficio).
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

    -- Tarjetas recargables: el saldo ya es su beneficio
    IF @strRateKey = 'TR'
    BEGIN
        SELECT 0 AS Exitoso, 'Los tickets de tarjeta recargable no admiten descuento de catálogo' AS Mensaje,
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

    UPDATE dbo.IOT_Vehiculos
    SET Descuento = @CodigoDescuento
    WHERE Id = @IdVehiculo;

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
-- 9. ALTER — IOT_sp_CalcularMonto
--    Cambios:
--      * Si strRateKey='TR': lee el saldo de la tarjeta (Placa=código),
--        calcula MontoDebitar / MontoEnCaja y MontoCalculado pasa a ser
--        lo que paga en caja. Fuerza EstadoCobro='DEBE_PAGAR' si el
--        total > 0 (obliga a registrar el pago para ejecutar el débito).
--      * 5 columnas nuevas al FINAL de todos los resultsets
--        (aditivas — clientes que las ignoran no se rompen).
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.IOT_sp_CalcularMonto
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
    DECLARE @TipoDescuento          VARCHAR(20)   = NULL;
    DECLARE @ValorDescuento         DECIMAL(10,2) = 0;

    -- Tarjeta recargable (NULL cuando el ticket no es TR)
    DECLARE @SaldoTarjeta           DECIMAL(10,2) = NULL;
    DECLARE @MontoDebitar           DECIMAL(10,2) = NULL;
    DECLARE @MontoEnCaja            DECIMAL(10,2) = NULL;
    DECLARE @FondosSuficientes      BIT           = NULL;
    DECLARE @MensajeTarjeta         NVARCHAR(200) = NULL;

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
               0.00 AS MontoSinDescuento,
               NULL AS SaldoTarjeta, NULL AS MontoDebitar, NULL AS MontoEnCaja,
               NULL AS FondosSuficientes, NULL AS MensajeTarjeta;
        RETURN;
    END

    -- Resolver el descuento contra el catálogo (solo activos).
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
                    0.00                   AS MontoSinDescuento,
                    NULL                   AS SaldoTarjeta,
                    NULL                   AS MontoDebitar,
                    NULL                   AS MontoEnCaja,
                    NULL                   AS FondosSuficientes,
                    NULL                   AS MensajeTarjeta;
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
                    @MontoFijo                                       AS MontoSinDescuento,
                    NULL                                             AS SaldoTarjeta,
                    NULL                                             AS MontoDebitar,
                    NULL                                             AS MontoEnCaja,
                    NULL                                             AS FondosSuficientes,
                    NULL                                             AS MensajeTarjeta;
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
                @MontoFijo          AS MontoSinDescuento,
                NULL                AS SaldoTarjeta,
                NULL                AS MontoDebitar,
                NULL                AS MontoEnCaja,
                NULL                AS FondosSuficientes,
                NULL                AS MensajeTarjeta;
            RETURN;
        END
    END

    -- ============================================================
    -- FLUJO NORMAL (todas las demás tarifas, incluida TR)
    -- ============================================================

    SELECT TOP 1
        @CobroIndefinido   = ISNULL(CobroIndefinido,   0),
        @PrecioPorHora     = ISNULL(PrecioPorHora,     1.50),
        @Precio1Hora       = ISNULL(Precio1Hora,       1.50),
        @Precio2Horas      = ISNULL(Precio2Horas,      3.00),
        @PrecioDiaCompleto = ISNULL(PrecioDiaCompleto, 4.50)
    FROM dbo.IOT_Tarifas
    WHERE Activa = 1 AND strRateKey = @strRateKey;

    IF @PrecioPorHora IS NULL
    BEGIN
        SELECT TOP 1
            @CobroIndefinido   = ISNULL(CobroIndefinido,   0),
            @PrecioPorHora     = ISNULL(PrecioPorHora,     1.50),
            @Precio1Hora       = ISNULL(Precio1Hora,       1.50),
            @Precio2Horas      = ISNULL(Precio2Horas,      3.00),
            @PrecioDiaCompleto = ISNULL(PrecioDiaCompleto, 4.50)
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

    -- Redondeo hacia ARRIBA a múltiplo de $0.05
    SET @MontoCalculado = CEILING(CAST(@MontoCalculado AS DECIMAL(18,4)) * 20) / 20.0;
    SET @MontoSinDescuento = CEILING(CAST(ISNULL(@MontoSinDescuento,0) AS DECIMAL(18,4)) * 20) / 20.0;

    -- ============================================================
    -- TARJETA RECARGABLE ('TR')
    --   El saldo paga todo o parte; el resto pasa por caja.
    --   MontoCalculado = lo que paga en caja (total - débito).
    -- ============================================================
    IF @strRateKey = 'TR'
    BEGIN
        SELECT @SaldoTarjeta = Saldo
        FROM dbo.IOT_TarjetasRecargables
        WHERE CodigoTarjeta = @Placa AND Activa = 1;

        IF @SaldoTarjeta IS NULL
        BEGIN
            SET @SaldoTarjeta = 0;
            SET @MensajeTarjeta = 'La tarjeta no existe o está inactiva — el pago debe ser en caja';
        END

        SET @MontoDebitar = CASE WHEN @SaldoTarjeta >= @MontoCalculado
                                 THEN @MontoCalculado ELSE @SaldoTarjeta END;
        SET @MontoEnCaja  = @MontoCalculado - @MontoDebitar;
        SET @FondosSuficientes = CASE WHEN @SaldoTarjeta >= @MontoCalculado THEN 1 ELSE 0 END;

        IF @MontoCalculado > 0 AND @MensajeTarjeta IS NULL
            SET @MensajeTarjeta =
                CASE
                    WHEN @SaldoTarjeta <= 0
                        THEN 'SALDO INSUFICIENTE — recargue la tarjeta o pague en caja'
                    WHEN @FondosSuficientes = 1
                        THEN 'Pago completo con saldo de tarjeta ($' + CAST(@MontoDebitar AS VARCHAR(20)) + ')'
                    ELSE
                        'Saldo parcial: $' + CAST(@MontoDebitar AS VARCHAR(20))
                        + ' de tarjeta + $' + CAST(@MontoEnCaja AS VARCHAR(20)) + ' en caja'
                END;

        -- Lo que pasa por caja:
        SET @MontoCalculado = @MontoEnCaja;
    END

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
            -- TR con total > 0 siempre pasa por el registro de pago
            -- (aunque la caja sea $0, el débito debe ejecutarse)
            WHEN @strRateKey = 'TR' AND ISNULL(@MontoEnCaja,0) + ISNULL(@MontoDebitar,0) > 0 THEN 'DEBE_PAGAR'
            WHEN @MontoCalculado > 0 THEN 'DEBE_PAGAR'
            ELSE 'GRATIS'
        END AS EstadoCobro,
        @Descuento             AS Descuento,
        @TipoDescuento         AS TipoDescuento,
        @ValorDescuento        AS ValorDescuento,
        @MontoSinDescuento     AS MontoSinDescuento,
        -- Columnas tarjeta recargable (NULL en tickets normales)
        @SaldoTarjeta          AS SaldoTarjeta,
        @MontoDebitar          AS MontoDebitar,
        @MontoEnCaja           AS MontoEnCaja,
        @FondosSuficientes     AS FondosSuficientes,
        @MensajeTarjeta        AS MensajeTarjeta;
END
GO

-- ============================================================
-- 10. ALTER — IOT_sp_RegistrarPagoDesdeApp
--     Cambios:
--       * Si el ticket es 'TR': recalcula el desglose, DEBITA el saldo
--         de la tarjeta (MIN(saldo,total)) dentro de la transacción,
--         registra movimiento DEBITO, guarda MontoDebitoTarjeta y
--         OperationType=4. El ticket queda pagado atómicamente.
--       * Columnas extra en el resultset: MontoDebitoTarjeta,
--         SaldoRestanteTarjeta (NULL para tickets normales).
--     Tickets normales: flujo IDÉNTICO al actual.
-- ============================================================
CREATE OR ALTER PROCEDURE dbo.IOT_sp_RegistrarPagoDesdeApp
    @Placa NVARCHAR(50),
    @Monto DECIMAL(10,2),
    @IdPayDevice INT,
    @strRateKey VARCHAR(10) = 'L',
    @OperationType INT = 1
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @IdVehiculo INT;
    DECLARE @EstadoActual VARCHAR(20);
    DECLARE @YaPagado BIT;
    DECLARE @RateKeyTicket VARCHAR(10);

    BEGIN TRANSACTION;

    BEGIN TRY
        SELECT @IdVehiculo = Id,
               @EstadoActual = Estado,
               @YaPagado = ISNULL(bitPaid, 0),
               @RateKeyTicket = ISNULL(strRateKey, 'L')
        FROM dbo.IOT_Vehiculos WHERE Placa = @Placa AND Estado = 'DENTRO';

        IF @IdVehiculo IS NULL
        BEGIN
            ROLLBACK TRANSACTION;
            SELECT 0 AS Exitoso, 'No se encontró el vehículo en el parqueo' AS Mensaje, NULL AS IdVehiculo, NULL AS MontoRegistrado, NULL AS FechaPago, NULL AS IdPayDevice,
                   NULL AS MontoDebitoTarjeta, NULL AS SaldoRestanteTarjeta;
            RETURN;
        END

        IF @YaPagado = 1
        BEGIN
            ROLLBACK TRANSACTION;
            SELECT 0 AS Exitoso, 'El vehículo ya tiene un pago registrado' AS Mensaje, @IdVehiculo AS IdVehiculo, NULL AS MontoRegistrado, NULL AS FechaPago, NULL AS IdPayDevice,
                   NULL AS MontoDebitoTarjeta, NULL AS SaldoRestanteTarjeta;
            RETURN;
        END

        -- ========================================================
        -- TICKET DE TARJETA RECARGABLE: débito interno del saldo
        -- ========================================================
        IF @RateKeyTicket = 'TR'
        BEGIN
            DECLARE @MontoDebitar DECIMAL(10,2), @MontoEnCaja DECIMAL(10,2);

            CREATE TABLE #Calc (
                TiempoTotalMinutos INT, TiempoCobrableMinutos INT,
                MontoCalculado DECIMAL(10,2), PrecioPorHora DECIMAL(10,2),
                PrecioMinimo DECIMAL(10,2), YaPago BIT, EstadoCobro VARCHAR(30),
                Descuento VARCHAR(10), TipoDescuento VARCHAR(20), ValorDescuento DECIMAL(10,2),
                MontoSinDescuento DECIMAL(10,2), SaldoTarjeta DECIMAL(10,2),
                MontoDebitar DECIMAL(10,2), MontoEnCaja DECIMAL(10,2),
                FondosSuficientes BIT, MensajeTarjeta NVARCHAR(200)
            );
            INSERT INTO #Calc EXEC dbo.IOT_sp_CalcularMonto @Placa;

            SELECT TOP 1
                @MontoDebitar = ISNULL(MontoDebitar, 0),
                @MontoEnCaja  = ISNULL(MontoEnCaja, 0)
            FROM #Calc;

            -- El @Monto recibido debe ser lo que pasa por caja
            IF ABS(ISNULL(@Monto,0) - @MontoEnCaja) > 0.051
            BEGIN
                ROLLBACK TRANSACTION;
                SELECT 0 AS Exitoso,
                       'El monto en caja no coincide con el cálculo actual ($'
                       + CAST(@MontoEnCaja AS VARCHAR(20)) + ') — vuelva a consultar' AS Mensaje,
                       @IdVehiculo AS IdVehiculo, NULL AS MontoRegistrado, NULL AS FechaPago, NULL AS IdPayDevice,
                       NULL AS MontoDebitoTarjeta, NULL AS SaldoRestanteTarjeta;
                RETURN;
            END

            DECLARE @SaldoRestante DECIMAL(10,2) = NULL;

            IF @MontoDebitar > 0
            BEGIN
                DECLARE @IdTarjeta INT, @SaldoAntes DECIMAL(10,2);
                SELECT @IdTarjeta = Id, @SaldoAntes = Saldo
                FROM dbo.IOT_TarjetasRecargables
                WHERE CodigoTarjeta = @Placa AND Activa = 1;

                UPDATE dbo.IOT_TarjetasRecargables
                SET Saldo = Saldo - @MontoDebitar, FechaModificacion = GETDATE()
                WHERE Id = @IdTarjeta AND Saldo >= @MontoDebitar;

                IF @@ROWCOUNT = 0
                BEGIN
                    ROLLBACK TRANSACTION;
                    SELECT 0 AS Exitoso, 'Saldo insuficiente en la tarjeta — recargue o vuelva a consultar' AS Mensaje,
                           @IdVehiculo AS IdVehiculo, NULL AS MontoRegistrado, NULL AS FechaPago, NULL AS IdPayDevice,
                           NULL AS MontoDebitoTarjeta, NULL AS SaldoRestanteTarjeta;
                    RETURN;
                END

                SET @SaldoRestante = @SaldoAntes - @MontoDebitar;
                SET @OperationType = 4;

                INSERT INTO dbo.IOT_MovimientosTarjeta (
                    IdTarjeta, TipoMovimiento, Monto, MetodoPago,
                    SaldoAnterior, SaldoNuevo, IdVehiculo, IdDispositivo, Observacion
                )
                VALUES (
                    @IdTarjeta, 'DEBITO', @MontoDebitar, NULL,
                    @SaldoAntes, @SaldoRestante, @IdVehiculo, CAST(@IdPayDevice AS NVARCHAR(50)),
                    'Débito por pago de ticket ' + @Placa
                );
            END

            UPDATE dbo.IOT_Vehiculos
            SET bitPaid = 1,
                Monto = @MontoEnCaja + @MontoDebitar,   -- total del servicio
                MontoDebitoTarjeta = CASE WHEN @MontoDebitar > 0 THEN @MontoDebitar END,
                FechaPago = GETDATE(),
                IdPayDevice = @IdPayDevice,
                OperationType = @OperationType
            WHERE Id = @IdVehiculo;

            COMMIT TRANSACTION;

            -- Log del débito
            IF @MontoDebitar > 0
            BEGIN
                DECLARE @IdTipoLog INT = (SELECT Id FROM dbo.IOT_TiposLogs WHERE Nombre = 'TARJETA_DEBITO' AND Activo = 1);
                DECLARE @IdDisp    NVARCHAR(50) = CAST(@IdPayDevice AS NVARCHAR(50));
                DECLARE @DatosLog NVARCHAR(255) = 'Débito $' + CAST(@MontoDebitar AS VARCHAR(20))
                    + ' de ' + @Placa + ' en ticket #' + CAST(@IdVehiculo AS VARCHAR(10))
                    + ' — saldo $' + CAST(@SaldoRestante AS VARCHAR(20));
                IF @IdTipoLog IS NOT NULL
                    EXEC dbo.IOT_sp_RegistroLog
                        @IdTipoLog        = @IdTipoLog,
                        @Placa            = @Placa,
                        @IdDispositivo    = @IdDisp,
                        @DatosAdicionales = @DatosLog;
            END

            SELECT 1 AS Exitoso,
                   CASE WHEN @MontoDebitar > 0
                        THEN 'Pago registrado: $' + CAST(@MontoDebitar AS VARCHAR(20))
                             + ' de tarjeta + $' + CAST(@MontoEnCaja AS VARCHAR(20)) + ' en caja'
                        ELSE 'Pago registrado correctamente' END AS Mensaje,
                   @IdVehiculo AS IdVehiculo,
                   @MontoEnCaja + @MontoDebitar AS MontoRegistrado,
                   GETDATE() AS FechaPago, @IdPayDevice AS IdPayDevice,
                   CASE WHEN @MontoDebitar > 0 THEN @MontoDebitar END AS MontoDebitoTarjeta,
                   @SaldoRestante AS SaldoRestanteTarjeta;
            RETURN;
        END

        -- ========================================================
        -- TICKET NORMAL: flujo idéntico al original
        -- ========================================================
        UPDATE dbo.IOT_Vehiculos
        SET bitPaid = 1, Monto = @Monto, FechaPago = GETDATE(), IdPayDevice = @IdPayDevice, OperationType = @OperationType
        WHERE Id = @IdVehiculo;

        COMMIT TRANSACTION;

        SELECT 1 AS Exitoso, 'Pago registrado correctamente' AS Mensaje, @IdVehiculo AS IdVehiculo, @Monto AS MontoRegistrado, GETDATE() AS FechaPago, @IdPayDevice AS IdPayDevice,
               NULL AS MontoDebitoTarjeta, NULL AS SaldoRestanteTarjeta;

    END TRY
    BEGIN CATCH
        ROLLBACK TRANSACTION;
        SELECT 0 AS Exitoso, ERROR_MESSAGE() AS Mensaje, NULL AS IdVehiculo, NULL AS MontoRegistrado, NULL AS FechaPago, NULL AS IdPayDevice,
               NULL AS MontoDebitoTarjeta, NULL AS SaldoRestanteTarjeta;
    END CATCH
END
GO

PRINT '=== Script TARJETAS RECARGABLES completado ===';
GO
