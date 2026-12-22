-- =============================================================
-- 2026-12-22 — Admin de dispositivos desde el portal
-- -------------------------------------------------------------
-- ALTER de IOT_sp_ListarDispositivos: agrega al resultset las
-- columnas de identidad y capacidades (IdNumerico, MacImpresora,
-- flags Permite*). Los consumidores que leen por nombre no se
-- afectan; la app Android ni siquiera usa este SP.
-- =============================================================

CREATE OR ALTER PROCEDURE [dbo].[IOT_sp_ListarDispositivos]
AS
BEGIN
    SELECT
        Id,
        IdDispositivo,
        NombreDispositivo,
        TipoDispositivo,
        MacAddress,
        Activo,
        FechaRegistro,
        IdNumerico,
        IdEntryDevice,
        IdExitDevice,
        MacImpresora,
        ISNULL(PermiteEntrada, 1)       AS PermiteEntrada,
        ISNULL(PermiteSalida, 1)        AS PermiteSalida,
        ISNULL(PermiteCobro, 1)         AS PermiteCobro,
        ISNULL(PermiteRecarga, 1)       AS PermiteRecarga,
        ISNULL(PermiteReimpresion, 1)   AS PermiteReimpresion,
        ISNULL(PermiteTicketPerdido, 1) AS PermiteTicketPerdido,
        ISNULL(PermiteCortes, 1)        AS PermiteCortes
    FROM IOT_Dispositivos
    ORDER BY FechaRegistro DESC;
END;
GO
