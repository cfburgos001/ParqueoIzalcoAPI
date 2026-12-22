-- =============================================================
-- 2026-12-22 — Recargas de tarjeta en Reporte X / Cierre
--
-- Las recargas (IOT_MovimientosTarjeta TipoMovimiento='RECARGA')
-- meten efectivo/tarjeta a caja SIN ser pago de ticket, por lo que
-- no entraban en MontoTotal. Se agregan como columnas NUEVAS al
-- final del resultset de GenerarReporteX y RegistrarCierre:
--   CantidadRecargas, MontoRecargasEfectivo, MontoRecargasTarjeta,
--   MontoRecargas (total).
-- MontoTotal sigue siendo SOLO pagos de tickets (sin cambios).
-- Filtradas por el dispositivo del corte y por el rango
-- apertura→cierre, igual que los pagos.
--
-- También persiste MontoRecargas/CantidadRecargas en
-- IOT_AperturaCierre (columnas nuevas NULL → historial correcto).
-- Idempotente.
-- =============================================================

-- Columnas de persistencia (opcionales, NULL en cortes viejos)
IF NOT EXISTS (SELECT 1 FROM sys.columns
               WHERE object_id = OBJECT_ID('IOT_AperturaCierre') AND name = 'MontoRecargas')
    ALTER TABLE IOT_AperturaCierre ADD MontoRecargas DECIMAL(10,2) NULL;
GO
IF NOT EXISTS (SELECT 1 FROM sys.columns
               WHERE object_id = OBJECT_ID('IOT_AperturaCierre') AND name = 'CantidadRecargas')
    ALTER TABLE IOT_AperturaCierre ADD CantidadRecargas INT NULL;
GO

-- =============================================================
-- IOT_sp_GenerarReporteX
-- =============================================================
CREATE OR ALTER PROCEDURE [dbo].[IOT_sp_GenerarReporteX]
    @IdOperador INT,
    @NombreOperador VARCHAR(200),
    @IdDispositivo VARCHAR(50)
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Id INT;
    DECLARE @FechaOperacion DATETIME = GETDATE();
    DECLARE @FechaApertura DATETIME;
    DECLARE @MontoTotal DECIMAL(10, 2) = 0.00;
    DECLARE @CantidadVehiculos INT = 0;
    DECLARE @VehiculosDentro INT = 0;
    DECLARE @VehiculosDetalle VARCHAR(MAX);

    -- Recargas de tarjeta del turno
    DECLARE @CantidadRecargas INT = 0;
    DECLARE @MontoRecargasEfectivo DECIMAL(10, 2) = 0.00;
    DECLARE @MontoRecargasTarjeta DECIMAL(10, 2) = 0.00;

    -- IdPayDevice numérico del dispositivo
    DECLARE @IdPayDevice INT;
    SELECT @IdPayDevice = IdNumerico
    FROM IOT_Dispositivos
    WHERE IdDispositivo = @IdDispositivo;

    BEGIN TRY
        -- Buscar la última apertura sin cierre
        SELECT TOP 1 @FechaApertura = FechaOperacion
        FROM IOT_AperturaCierre
        WHERE TipoOperacion = 'APERTURA'
        AND IdDispositivo = @IdDispositivo
        AND NOT EXISTS (
            SELECT 1
            FROM IOT_AperturaCierre c
            WHERE c.TipoOperacion = 'CIERRE'
            AND c.IdDispositivo = @IdDispositivo
            AND c.FechaOperacion > IOT_AperturaCierre.FechaOperacion
        )
        ORDER BY FechaOperacion DESC;

        IF @FechaApertura IS NULL
        BEGIN
            SELECT
                0 AS Exitoso,
                'No se encontró una apertura activa. Debe realizar una apertura primero.' AS Mensaje,
                NULL AS Id,
                NULL AS FechaOperacion,
                NULL AS MontoTotal,
                NULL AS CantidadVehiculos,
                NULL AS VehiculosDentro,
                NULL AS VehiculosDetalle,
                NULL AS CantidadRecargas,
                NULL AS MontoRecargasEfectivo,
                NULL AS MontoRecargasTarjeta,
                NULL AS MontoRecargas;
            RETURN;
        END

        -- Solo pagos de este dispositivo
        SELECT @MontoTotal = ISNULL(SUM(Monto), 0.00)
        FROM IOT_Vehiculos
        WHERE bitPaid = 1
        AND FechaPago >= @FechaApertura
        AND FechaPago <= @FechaOperacion
        AND IdPayDevice = @IdPayDevice;

        SELECT @CantidadVehiculos = COUNT(*)
        FROM IOT_Vehiculos
        WHERE bitPaid = 1
        AND FechaPago >= @FechaApertura
        AND FechaPago <= @FechaOperacion
        AND IdPayDevice = @IdPayDevice;

        -- Recargas de tarjeta hechas en este dispositivo en el turno
        SELECT
            @CantidadRecargas = COUNT(*),
            @MontoRecargasEfectivo = ISNULL(SUM(CASE WHEN MetodoPago = 1 THEN Monto END), 0.00),
            @MontoRecargasTarjeta  = ISNULL(SUM(CASE WHEN MetodoPago = 2 THEN Monto END), 0.00)
        FROM IOT_MovimientosTarjeta
        WHERE TipoMovimiento = 'RECARGA'
        AND Fecha >= @FechaApertura
        AND Fecha <= @FechaOperacion
        AND IdDispositivo = @IdDispositivo;

        -- Solo vehículos de este dispositivo
        SELECT @VehiculosDentro = COUNT(*)
        FROM IOT_Vehiculos
        WHERE Estado = 'DENTRO'
        AND IdDispositivoEntrada = @IdDispositivo;

        SELECT @VehiculosDetalle = (
            SELECT
                Placa,
                FechaEntrada,
                ISNULL(bitPaid, 0) as Pagado,
                ISNULL(Monto, 0.00) as Monto,
                strRateKey as TipoVehiculo
            FROM IOT_Vehiculos
            WHERE Estado = 'DENTRO'
            AND IdDispositivoEntrada = @IdDispositivo
            FOR JSON PATH
        );

        INSERT INTO IOT_AperturaCierre (
            TipoOperacion, FechaOperacion, IdOperador, NombreOperador,
            IdDispositivo, MontoTotalCobrado, CantidadVehiculos, VehiculosDentro, VehiculosDetalle,
            MontoRecargas, CantidadRecargas
        )
        VALUES (
            'REPORTE_X', @FechaOperacion, @IdOperador, @NombreOperador,
            @IdDispositivo, @MontoTotal, @CantidadVehiculos, @VehiculosDentro, @VehiculosDetalle,
            @MontoRecargasEfectivo + @MontoRecargasTarjeta, @CantidadRecargas
        );

        SET @Id = SCOPE_IDENTITY();

        SELECT
            1 AS Exitoso,
            'Reporte X generado correctamente' AS Mensaje,
            @Id AS Id,
            @FechaOperacion AS FechaOperacion,
            @FechaApertura AS FechaApertura,
            @MontoTotal AS MontoTotal,
            @CantidadVehiculos AS CantidadVehiculos,
            @VehiculosDentro AS VehiculosDentro,
            @VehiculosDetalle AS VehiculosDetalle,
            @CantidadRecargas AS CantidadRecargas,
            @MontoRecargasEfectivo AS MontoRecargasEfectivo,
            @MontoRecargasTarjeta AS MontoRecargasTarjeta,
            @MontoRecargasEfectivo + @MontoRecargasTarjeta AS MontoRecargas;

    END TRY
    BEGIN CATCH
        SELECT
            0 AS Exitoso,
            ERROR_MESSAGE() AS Mensaje,
            NULL AS Id, NULL AS FechaOperacion, NULL AS FechaApertura,
            NULL AS MontoTotal, NULL AS CantidadVehiculos, NULL AS VehiculosDentro, NULL AS VehiculosDetalle,
            NULL AS CantidadRecargas, NULL AS MontoRecargasEfectivo,
            NULL AS MontoRecargasTarjeta, NULL AS MontoRecargas;
    END CATCH
END
GO

-- =============================================================
-- IOT_sp_RegistrarCierre
-- =============================================================
CREATE OR ALTER PROCEDURE [dbo].[IOT_sp_RegistrarCierre]
    @IdOperador INT,
    @NombreOperador VARCHAR(200),
    @IdDispositivo VARCHAR(50)
AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Id INT;
    DECLARE @FechaOperacion DATETIME = GETDATE();
    DECLARE @FechaApertura DATETIME;
    DECLARE @MontoTotal DECIMAL(10, 2) = 0.00;
    DECLARE @CantidadVehiculos INT = 0;
    DECLARE @VehiculosDentro INT = 0;
    DECLARE @VehiculosDetalle VARCHAR(MAX);

    -- Recargas de tarjeta del turno
    DECLARE @CantidadRecargas INT = 0;
    DECLARE @MontoRecargasEfectivo DECIMAL(10, 2) = 0.00;
    DECLARE @MontoRecargasTarjeta DECIMAL(10, 2) = 0.00;

    -- IdPayDevice numérico del dispositivo
    DECLARE @IdPayDevice INT;
    SELECT @IdPayDevice = IdNumerico
    FROM IOT_Dispositivos
    WHERE IdDispositivo = @IdDispositivo;

    BEGIN TRY
        -- Buscar la última apertura sin cierre para ESTE dispositivo
        SELECT TOP 1 @FechaApertura = FechaOperacion
        FROM IOT_AperturaCierre
        WHERE TipoOperacion = 'APERTURA'
        AND IdDispositivo = @IdDispositivo
        AND NOT EXISTS (
            SELECT 1
            FROM IOT_AperturaCierre c
            WHERE c.TipoOperacion = 'CIERRE'
            AND c.IdDispositivo = @IdDispositivo
            AND c.FechaOperacion > IOT_AperturaCierre.FechaOperacion
        )
        ORDER BY FechaOperacion DESC;

        IF @FechaApertura IS NULL
        BEGIN
            SELECT
                0 AS Exitoso,
                'No se encontró una apertura activa. Debe realizar una apertura primero.' AS Mensaje,
                NULL AS Id,
                NULL AS FechaOperacion,
                NULL AS MontoTotal,
                NULL AS CantidadVehiculos,
                NULL AS VehiculosDentro,
                NULL AS VehiculosDetalle,
                NULL AS CantidadRecargas,
                NULL AS MontoRecargasEfectivo,
                NULL AS MontoRecargasTarjeta,
                NULL AS MontoRecargas;
            RETURN;
        END

        -- Monto total cobrado SOLO por este dispositivo (tickets)
        SELECT @MontoTotal = ISNULL(SUM(Monto), 0.00)
        FROM IOT_Vehiculos
        WHERE bitPaid = 1
        AND FechaPago >= @FechaApertura
        AND FechaPago <= @FechaOperacion
        AND IdPayDevice = @IdPayDevice;

        SELECT @CantidadVehiculos = COUNT(*)
        FROM IOT_Vehiculos
        WHERE bitPaid = 1
        AND FechaPago >= @FechaApertura
        AND FechaPago <= @FechaOperacion
        AND IdPayDevice = @IdPayDevice;

        -- Recargas de tarjeta hechas en este dispositivo en el turno
        SELECT
            @CantidadRecargas = COUNT(*),
            @MontoRecargasEfectivo = ISNULL(SUM(CASE WHEN MetodoPago = 1 THEN Monto END), 0.00),
            @MontoRecargasTarjeta  = ISNULL(SUM(CASE WHEN MetodoPago = 2 THEN Monto END), 0.00)
        FROM IOT_MovimientosTarjeta
        WHERE TipoMovimiento = 'RECARGA'
        AND Fecha >= @FechaApertura
        AND Fecha <= @FechaOperacion
        AND IdDispositivo = @IdDispositivo;

        -- Vehículos dentro que entraron por ESTE dispositivo
        SELECT @VehiculosDentro = COUNT(*)
        FROM IOT_Vehiculos
        WHERE Estado = 'DENTRO'
        AND IdDispositivoEntrada = @IdDispositivo;

        SELECT @VehiculosDetalle = (
            SELECT
                Placa,
                FechaEntrada,
                ISNULL(bitPaid, 0) as Pagado,
                ISNULL(Monto, 0.00) as Monto,
                strRateKey as TipoVehiculo
            FROM IOT_Vehiculos
            WHERE Estado = 'DENTRO'
            AND IdDispositivoEntrada = @IdDispositivo
            FOR JSON PATH
        );

        INSERT INTO IOT_AperturaCierre (
            TipoOperacion, FechaOperacion, IdOperador, NombreOperador,
            IdDispositivo, MontoTotalCobrado, CantidadVehiculos, VehiculosDentro, VehiculosDetalle,
            MontoRecargas, CantidadRecargas
        )
        VALUES (
            'CIERRE', @FechaOperacion, @IdOperador, @NombreOperador,
            @IdDispositivo, @MontoTotal, @CantidadVehiculos, @VehiculosDentro, @VehiculosDetalle,
            @MontoRecargasEfectivo + @MontoRecargasTarjeta, @CantidadRecargas
        );

        SET @Id = SCOPE_IDENTITY();

        SELECT
            1 AS Exitoso,
            'Cierre registrado correctamente' AS Mensaje,
            @Id AS Id,
            @FechaOperacion AS FechaOperacion,
            @FechaApertura AS FechaApertura,
            @MontoTotal AS MontoTotal,
            @CantidadVehiculos AS CantidadVehiculos,
            @VehiculosDentro AS VehiculosDentro,
            @VehiculosDetalle AS VehiculosDetalle,
            @CantidadRecargas AS CantidadRecargas,
            @MontoRecargasEfectivo AS MontoRecargasEfectivo,
            @MontoRecargasTarjeta AS MontoRecargasTarjeta,
            @MontoRecargasEfectivo + @MontoRecargasTarjeta AS MontoRecargas;

    END TRY
    BEGIN CATCH
        SELECT
            0 AS Exitoso,
            ERROR_MESSAGE() AS Mensaje,
            NULL AS Id, NULL AS FechaOperacion, NULL AS FechaApertura,
            NULL AS MontoTotal, NULL AS CantidadVehiculos, NULL AS VehiculosDentro, NULL AS VehiculosDetalle,
            NULL AS CantidadRecargas, NULL AS MontoRecargasEfectivo,
            NULL AS MontoRecargasTarjeta, NULL AS MontoRecargas;
    END CATCH
END
GO
