namespace ParqueoIzalcoAPI.Models
{
    /// <summary>
    /// Dispositivo del sitio (handheld, ENTRY/EXIT, PayStation) con sus
    /// capacidades de app y la MAC de la impresora térmica asignada.
    /// </summary>
    public class DispositivoItem
    {
        public int Id { get; set; }
        public string IdDispositivo { get; set; } = "";
        public string NombreDispositivo { get; set; } = "";
        public string TipoDispositivo { get; set; } = "";
        public string? MacAddress { get; set; }
        public bool Activo { get; set; }
        public DateTime FechaRegistro { get; set; }
        public int? IdNumerico { get; set; }
        public int? IdEntryDevice { get; set; }
        public int? IdExitDevice { get; set; }
        public string? MacImpresora { get; set; }
        public bool PermiteEntrada { get; set; }
        public bool PermiteSalida { get; set; }
        public bool PermiteCobro { get; set; }
        public bool PermiteRecarga { get; set; }
        public bool PermiteReimpresion { get; set; }
        public bool PermiteTicketPerdido { get; set; }
        public bool PermiteCortes { get; set; }
    }

    /// <summary>
    /// Actualización de la config de un dispositivo. Los campos null
    /// conservan su valor actual en BD (el SP usa ISNULL).
    /// </summary>
    public class ActualizarConfigDispositivoRequest
    {
        public string IdDispositivo { get; set; } = "";
        public string? MacImpresora { get; set; }
        public bool? PermiteEntrada { get; set; }
        public bool? PermiteSalida { get; set; }
        public bool? PermiteCobro { get; set; }
        public bool? PermiteRecarga { get; set; }
        public bool? PermiteReimpresion { get; set; }
        public bool? PermiteTicketPerdido { get; set; }
        public bool? PermiteCortes { get; set; }
    }

    /// <summary>
    /// Fila de la matriz de permisos por rol (IOT_PermisosApp).
    /// Admin siempre habilitado (solo lectura en la UI).
    /// </summary>
    public class PermisoAppItem
    {
        public string Accion { get; set; } = "";
        public string Descripcion { get; set; } = "";
        public bool PermiteOperador { get; set; }
        public bool PermiteCaja { get; set; }
        public bool PermiteAdmin { get; set; }
    }

    /// <summary>
    /// Actualización de un permiso de la matriz. null = conserva el valor.
    /// PermiteAdmin nunca se puede desactivar.
    /// </summary>
    public class ActualizarPermisoAppRequest
    {
        public string Accion { get; set; } = "";
        public bool? PermiteOperador { get; set; }
        public bool? PermiteCaja { get; set; }
    }

    public class DispositivoResponse
    {
        public bool Exitoso { get; set; }
        public string Mensaje { get; set; } = "";
    }
}
