namespace ParqueoIzalcoAPI.Models
{
    // =============================================
    // MODELOS PARA DESCUENTOS EN TICKETS
    // =============================================

    /// <summary>
    /// Tipo de descuento del catálogo IOT_TiposDescuentos
    /// </summary>
    public class TipoDescuento
    {
        public int Id { get; set; }
        public string Codigo { get; set; } = string.Empty;
        public string TipoDescuentoNombre { get; set; } = string.Empty; // PORCENTAJE | TIEMPO
        public decimal Valor { get; set; }
        public string? Descripcion { get; set; }
        public bool Activo { get; set; }
        public DateTime FechaCreacion { get; set; }
        public DateTime? FechaModificacion { get; set; }
        public string? UsuarioModificacion { get; set; }
    }

    /// <summary>
    /// Request para crear un tipo de descuento en el catálogo
    /// </summary>
    public class CrearTipoDescuentoRequest
    {
        public string Codigo { get; set; } = string.Empty;
        public string TipoDescuento { get; set; } = string.Empty; // PORCENTAJE | TIEMPO
        public decimal Valor { get; set; }
        public string? Descripcion { get; set; }
        public string? Usuario { get; set; }
    }

    /// <summary>
    /// Request para actualizar un tipo de descuento del catálogo
    /// </summary>
    public class ActualizarTipoDescuentoRequest
    {
        public int Id { get; set; }
        public string Codigo { get; set; } = string.Empty;
        public string TipoDescuento { get; set; } = string.Empty;
        public decimal Valor { get; set; }
        public string? Descripcion { get; set; }
        public bool Activo { get; set; } = true;
        public string? Usuario { get; set; }
    }

    /// <summary>
    /// Request para aplicar un descuento a un ticket por placa
    /// </summary>
    public class AplicarDescuentoRequest
    {
        public string Placa { get; set; } = string.Empty;
        public string CodigoDescuento { get; set; } = string.Empty;
        public int? IdOperador { get; set; }
        public string? NombreOperador { get; set; }
        public string? IdDispositivo { get; set; }
    }

    /// <summary>
    /// Request para quitar el descuento de un ticket
    /// </summary>
    public class QuitarDescuentoRequest
    {
        public string Placa { get; set; } = string.Empty;
        public int? IdOperador { get; set; }
        public string? NombreOperador { get; set; }
        public string? IdDispositivo { get; set; }
    }

    /// <summary>
    /// Response genérico de operaciones sobre el catálogo
    /// </summary>
    public class DescuentoResponse
    {
        public bool Exitoso { get; set; }
        public string Mensaje { get; set; } = string.Empty;
        public int? Id { get; set; }
    }

    /// <summary>
    /// Response de aplicar un descuento a un ticket
    /// </summary>
    public class AplicarDescuentoResponse
    {
        public bool Exitoso { get; set; }
        public string Mensaje { get; set; } = string.Empty;
        public int? IdVehiculo { get; set; }
        public string? DescuentoAnterior { get; set; }
        public string? DescuentoAplicado { get; set; }
        public string? TipoDescuento { get; set; }
        public decimal? ValorDescuento { get; set; }
    }

    /// <summary>
    /// Response de quitar el descuento de un ticket
    /// </summary>
    public class QuitarDescuentoResponse
    {
        public bool Exitoso { get; set; }
        public string Mensaje { get; set; } = string.Empty;
        public int? IdVehiculo { get; set; }
        public string? DescuentoRemovido { get; set; }
    }
}
