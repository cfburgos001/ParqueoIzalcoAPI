-- =============================================================
-- 2026-12-22 — Cortes de caja consultables desde el portal
-- -------------------------------------------------------------
-- Nuevo SP IOT_sp_ListarCierres: historial de IOT_AperturaCierre
-- con filtros por rango de fechas y dispositivo. Devuelve además
-- si el turno sigue abierto (APERTURA sin CIERRE posterior para
-- ese dispositivo+operador) para resaltarlo en la UI.
-- =============================================================

IF NOT EXISTS (SELECT 1 FROM sys.procedures WHERE name = 'IOT_sp_ListarCierres')
BEGIN
    EXEC('
    CREATE PROCEDURE [dbo].[IOT_sp_ListarCierres]
        @FechaDesde    DATETIME = NULL,
        @FechaHasta    DATETIME = NULL,
        @IdDispositivo NVARCHAR(50) = NULL
    AS
    BEGIN
        SET NOCOUNT ON;
        SELECT
            ac.Id,
            ac.TipoOperacion,
            ac.FechaOperacion,
            ac.IdOperador,
            ac.NombreOperador,
            ac.IdDispositivo,
            ac.MontoTotalCobrado,
            ac.CantidadVehiculos,
            ac.VehiculosDentro,
            ac.MontoRecargas,
            ac.CantidadRecargas,
            CASE
                WHEN ac.TipoOperacion = ''APERTURA'' AND NOT EXISTS (
                    SELECT 1 FROM IOT_AperturaCierre c
                    WHERE c.TipoOperacion = ''CIERRE''
                      AND c.IdDispositivo = ac.IdDispositivo
                      AND c.FechaOperacion > ac.FechaOperacion
                ) THEN 1 ELSE 0
            END AS TurnoAbierto
        FROM IOT_AperturaCierre ac
        WHERE (@FechaDesde    IS NULL OR ac.FechaOperacion >= @FechaDesde)
          AND (@FechaHasta    IS NULL OR ac.FechaOperacion < DATEADD(DAY, 1, @FechaHasta))
          AND (@IdDispositivo IS NULL OR ac.IdDispositivo = @IdDispositivo)
        ORDER BY ac.FechaOperacion DESC;
    END
    ');
END
GO
