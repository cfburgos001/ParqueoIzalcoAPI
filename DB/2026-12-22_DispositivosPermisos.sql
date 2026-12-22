-- =============================================================
-- 2026-12-22 — Capacidades por dispositivo + matriz de permisos
--
-- La app Android tenía la MAC de la impresora y los permisos por
-- rol quemados en código. Se mueven a BD:
--
-- 1) IOT_Dispositivos: columnas nuevas de capacidades (todas
--    default 1 — cero cambio de comportamiento hasta que el admin
--    apague algo) + MacImpresora (NULL → la app usa su default).
--    IMPORTANTE: los flags solo gobiernan qué muestra la APP en
--    ese perfil; los endpoints de ENTRY/EXIT/PS físicos siguen
--    escribiendo por sus SPs normalmente.
--
-- 2) IOT_PermisosApp: matriz Accion × Rol. El seed replica las
--    reglas actuales del código; cambiar un bit habilita/deniega
--    esa acción para ese rol sin recompilar. Permiso efectivo en
--    la app = rol ∩ dispositivo.
--
-- 3) IOT_sp_ObtenerDispositivo devuelve las columnas nuevas;
--    IOT_sp_ObtenerPermisosApp devuelve la matriz;
--    IOT_sp_ActualizarConfigDispositivo edita flags/MAC (params
--    opcionales, NULL conserva) — base para la página admin.
--
-- Idempotente.
-- =============================================================

-- ---------- 1) Columnas de capacidades ----------
IF NOT EXISTS (SELECT 1 FROM sys.columns WHERE object_id = OBJECT_ID('IOT_Dispositivos') AND name = 'MacImpresora')
    ALTER TABLE IOT_Dispositivos ADD MacImpresora NVARCHAR(17) NULL;
GO
IF NOT EXISTS (SELECT 1 FROM sys.columns WHERE object_id = OBJECT_ID('IOT_Dispositivos') AND name = 'PermiteEntrada')
    ALTER TABLE IOT_Dispositivos ADD PermiteEntrada BIT NOT NULL CONSTRAINT DF_Disp_PermiteEntrada DEFAULT 1;
GO
IF NOT EXISTS (SELECT 1 FROM sys.columns WHERE object_id = OBJECT_ID('IOT_Dispositivos') AND name = 'PermiteSalida')
    ALTER TABLE IOT_Dispositivos ADD PermiteSalida BIT NOT NULL CONSTRAINT DF_Disp_PermiteSalida DEFAULT 1;
GO
IF NOT EXISTS (SELECT 1 FROM sys.columns WHERE object_id = OBJECT_ID('IOT_Dispositivos') AND name = 'PermiteCobro')
    ALTER TABLE IOT_Dispositivos ADD PermiteCobro BIT NOT NULL CONSTRAINT DF_Disp_PermiteCobro DEFAULT 1;
GO
IF NOT EXISTS (SELECT 1 FROM sys.columns WHERE object_id = OBJECT_ID('IOT_Dispositivos') AND name = 'PermiteRecarga')
    ALTER TABLE IOT_Dispositivos ADD PermiteRecarga BIT NOT NULL CONSTRAINT DF_Disp_PermiteRecarga DEFAULT 1;
GO
IF NOT EXISTS (SELECT 1 FROM sys.columns WHERE object_id = OBJECT_ID('IOT_Dispositivos') AND name = 'PermiteReimpresion')
    ALTER TABLE IOT_Dispositivos ADD PermiteReimpresion BIT NOT NULL CONSTRAINT DF_Disp_PermiteReimpresion DEFAULT 1;
GO
IF NOT EXISTS (SELECT 1 FROM sys.columns WHERE object_id = OBJECT_ID('IOT_Dispositivos') AND name = 'PermiteTicketPerdido')
    ALTER TABLE IOT_Dispositivos ADD PermiteTicketPerdido BIT NOT NULL CONSTRAINT DF_Disp_PermiteTicketPerdido DEFAULT 1;
GO
IF NOT EXISTS (SELECT 1 FROM sys.columns WHERE object_id = OBJECT_ID('IOT_Dispositivos') AND name = 'PermiteCortes')
    ALTER TABLE IOT_Dispositivos ADD PermiteCortes BIT NOT NULL CONSTRAINT DF_Disp_PermiteCortes DEFAULT 1;
GO

-- ---------- 2) Matriz de permisos por rol ----------
IF NOT EXISTS (SELECT 1 FROM sys.tables WHERE name = 'IOT_PermisosApp')
BEGIN
    CREATE TABLE IOT_PermisosApp (
        Accion          NVARCHAR(30)  NOT NULL CONSTRAINT PK_PermisosApp PRIMARY KEY,
        Descripcion     NVARCHAR(200) NULL,
        PermiteOperador BIT NOT NULL CONSTRAINT DF_Permisos_Op  DEFAULT 1,
        PermiteCaja     BIT NOT NULL CONSTRAINT DF_Permisos_Cj  DEFAULT 1,
        PermiteAdmin    BIT NOT NULL CONSTRAINT DF_Permisos_Adm DEFAULT 1
    );
END
GO

-- Seed = reglas hardcodeadas actuales de la app (MERGE idempotente)
MERGE IOT_PermisosApp AS t
USING (VALUES
    ('ENTRADA',        'Registrar entrada de vehículos',         1, 0, 1),
    ('SALIDA',         'Registrar salida de vehículos',          1, 1, 1),
    ('COBRO',          'Cobrar tickets en punto de venta',       1, 1, 1),
    ('DESCUENTOS',     'Aplicar/quitar descuentos a tickets',    0, 1, 1),
    ('RECARGA',        'Recargar y crear tarjetas recargables',  0, 1, 1),
    ('REIMPRESION',    'Reimprimir tickets y facturas',          1, 1, 1),
    ('TICKET_PERDIDO', 'Emitir ticket extraviado',               1, 1, 1),
    ('CORTES',         'Apertura/cierre de turno y reporte X',   1, 1, 1),
    ('PLUMA',          'Abrir la pluma/barrera manualmente',     1, 0, 1),
    ('MANTENIMIENTO',  'Pantalla de mantenimiento y config',     0, 0, 1)
) AS s (Accion, Descripcion, PermiteOperador, PermiteCaja, PermiteAdmin)
ON t.Accion = s.Accion
WHEN NOT MATCHED THEN
    INSERT (Accion, Descripcion, PermiteOperador, PermiteCaja, PermiteAdmin)
    VALUES (s.Accion, s.Descripcion, s.PermiteOperador, s.PermiteCaja, s.PermiteAdmin);
GO

-- ---------- 3a) ObtenerDispositivo: columnas de capacidades ----------
CREATE OR ALTER PROCEDURE [dbo].[IOT_sp_ObtenerDispositivo]
    @IdDispositivo NVARCHAR(50)
AS
BEGIN
    SELECT
        Id,
        IdDispositivo,
        NombreDispositivo,
        TipoDispositivo,
        MacAddress,
        Activo,
        IdNumerico,
        MacImpresora,
        ISNULL(PermiteEntrada, 1)       AS PermiteEntrada,
        ISNULL(PermiteSalida, 1)        AS PermiteSalida,
        ISNULL(PermiteCobro, 1)         AS PermiteCobro,
        ISNULL(PermiteRecarga, 1)       AS PermiteRecarga,
        ISNULL(PermiteReimpresion, 1)   AS PermiteReimpresion,
        ISNULL(PermiteTicketPerdido, 1) AS PermiteTicketPerdido,
        ISNULL(PermiteCortes, 1)        AS PermiteCortes
    FROM IOT_Dispositivos
    WHERE IdDispositivo = @IdDispositivo
    AND Activo = 1;
END;
GO

-- ---------- 3b) Matriz de permisos ----------
IF NOT EXISTS (SELECT 1 FROM sys.procedures WHERE name = 'IOT_sp_ObtenerPermisosApp')
BEGIN
    EXEC('
    CREATE PROCEDURE [dbo].[IOT_sp_ObtenerPermisosApp]
    AS
    BEGIN
        SET NOCOUNT ON;
        SELECT Accion, Descripcion, PermiteOperador, PermiteCaja, PermiteAdmin
        FROM IOT_PermisosApp
        ORDER BY Accion;
    END
    ');
END
GO

-- ---------- 3c) Actualizar config del dispositivo (flags + MAC) ----------
IF NOT EXISTS (SELECT 1 FROM sys.procedures WHERE name = 'IOT_sp_ActualizarConfigDispositivo')
BEGIN
    EXEC('
    CREATE PROCEDURE [dbo].[IOT_sp_ActualizarConfigDispositivo]
        @IdDispositivo       NVARCHAR(50),
        @MacImpresora        NVARCHAR(17) = NULL,
        @PermiteEntrada      BIT = NULL,
        @PermiteSalida       BIT = NULL,
        @PermiteCobro        BIT = NULL,
        @PermiteRecarga      BIT = NULL,
        @PermiteReimpresion  BIT = NULL,
        @PermiteTicketPerdido BIT = NULL,
        @PermiteCortes       BIT = NULL
    AS
    BEGIN
        SET NOCOUNT ON;

        IF NOT EXISTS (SELECT 1 FROM IOT_Dispositivos WHERE IdDispositivo = @IdDispositivo)
        BEGIN
            SELECT 0 AS Exitoso, ''Dispositivo no encontrado'' AS Mensaje;
            RETURN;
        END

        UPDATE IOT_Dispositivos
        SET MacImpresora        = ISNULL(@MacImpresora, MacImpresora),
            PermiteEntrada      = ISNULL(@PermiteEntrada, PermiteEntrada),
            PermiteSalida       = ISNULL(@PermiteSalida, PermiteSalida),
            PermiteCobro        = ISNULL(@PermiteCobro, PermiteCobro),
            PermiteRecarga      = ISNULL(@PermiteRecarga, PermiteRecarga),
            PermiteReimpresion  = ISNULL(@PermiteReimpresion, PermiteReimpresion),
            PermiteTicketPerdido = ISNULL(@PermiteTicketPerdido, PermiteTicketPerdido),
            PermiteCortes       = ISNULL(@PermiteCortes, PermiteCortes)
        WHERE IdDispositivo = @IdDispositivo;

        SELECT 1 AS Exitoso, ''Configuración del dispositivo actualizada'' AS Mensaje;
    END
    ');
END
GO

-- ---------- 3d) Actualizar un permiso de la matriz por rol ----------
-- Admin siempre queda habilitado (PermiteAdmin no se toca).
IF NOT EXISTS (SELECT 1 FROM sys.procedures WHERE name = 'IOT_sp_ActualizarPermisoApp')
BEGIN
    EXEC('
    CREATE PROCEDURE [dbo].[IOT_sp_ActualizarPermisoApp]
        @Accion          NVARCHAR(30),
        @PermiteOperador BIT = NULL,
        @PermiteCaja     BIT = NULL
    AS
    BEGIN
        SET NOCOUNT ON;

        IF NOT EXISTS (SELECT 1 FROM IOT_PermisosApp WHERE Accion = @Accion)
        BEGIN
            SELECT 0 AS Exitoso, ''Acción no encontrada'' AS Mensaje;
            RETURN;
        END

        UPDATE IOT_PermisosApp
        SET PermiteOperador = ISNULL(@PermiteOperador, PermiteOperador),
            PermiteCaja     = ISNULL(@PermiteCaja, PermiteCaja)
        WHERE Accion = @Accion;

        SELECT 1 AS Exitoso, ''Permiso actualizado'' AS Mensaje;
    END
    ');
END
GO
