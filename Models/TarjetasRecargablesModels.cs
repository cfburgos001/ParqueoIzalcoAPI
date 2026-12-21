namespace ParqueoIzalcoAPI.Models
{
    // =============================================
    // TARJETAS RECARGABLES (strRateKey 'TR')
    // Tarjetas con saldo prepago: la tarjeta ES la placa
    // del ticket. Recargas reportables por método de pago.
    // =============================================

    /// <summary>
    /// Nivel de tarjeta recargable (NORMAL, VIP…)
    /// </summary>
    public class NivelTarjetaRecargable
    {
        public int Id { get; set; }
        public string Nombre { get; set; } = string.Empty;
        public string? Descripcion { get; set; }
        public bool Activa { get; set; }
    }

    /// <summary>
    /// Tarjeta recargable
    /// </summary>
    public class TarjetaRecargable
    {
        public int Id { get; set; }
        public string CodigoTarjeta { get; set; } = string.Empty;
        public string NombreTitular { get; set; } = string.Empty;
        public string IdentificacionTitular { get; set; } = string.Empty;
        public string TelefonoTitular { get; set; } = string.Empty;
        public int? IdCuenta { get; set; }
        public string? NombreCuenta { get; set; }
        public int IdNivel { get; set; }
        public string? Nivel { get; set; }
        public decimal Saldo { get; set; }
        public DateTime FechaVencimiento { get; set; }
        public bool Activa { get; set; }
        public DateTime? FechaCreacion { get; set; }
        public DateTime? FechaModificacion { get; set; }
        public string? Observacion { get; set; }
        public bool DentroAhora { get; set; }
        public DateTime? FechaEntradaDentro { get; set; }
    }

    /// <summary>
    /// Movimiento de saldo (ledger)
    /// </summary>
    public class MovimientoTarjeta
    {
        public int Id { get; set; }
        public string CodigoTarjeta { get; set; } = string.Empty;
        public string? NombreTitular { get; set; }
        public string TipoMovimiento { get; set; } = string.Empty;
        public decimal Monto { get; set; }
        public int? MetodoPago { get; set; }
        public string? MetodoPagoNombre { get; set; }
        public decimal SaldoAnterior { get; set; }
        public decimal SaldoNuevo { get; set; }
        public int? IdVehiculo { get; set; }
        public string? PlacaTicket { get; set; }
        public int? IdOperador { get; set; }
        public string? NombreOperador { get; set; }
        public string? IdDispositivo { get; set; }
        public DateTime Fecha { get; set; }
        public string? Observacion { get; set; }
    }

    /// <summary>
    /// Request para crear tarjeta recargable
    /// </summary>
    public class CrearTarjetaRecargableRequest
    {
        public string CodigoTarjeta { get; set; } = string.Empty;
        public string NombreTitular { get; set; } = string.Empty;
        public string IdentificacionTitular { get; set; } = string.Empty;
        public string TelefonoTitular { get; set; } = string.Empty;
        public int IdNivel { get; set; }
        public DateTime FechaVencimiento { get; set; }
        public int? IdCuenta { get; set; }
        public decimal SaldoInicial { get; set; } = 0;
        public int MetodoPago { get; set; } = 1; // 1=Efectivo, 2=Tarjeta
        public int? IdOperador { get; set; }
        public string? IdDispositivo { get; set; }
        public string? Observacion { get; set; }
    }

    /// <summary>
    /// Request para actualizar tarjeta recargable (no toca el saldo)
    /// </summary>
    public class ActualizarTarjetaRecargableRequest
    {
        public int Id { get; set; }
        public string? NombreTitular { get; set; }
        public string? IdentificacionTitular { get; set; }
        public string? TelefonoTitular { get; set; }
        public int? IdCuenta { get; set; }
        public int? IdNivel { get; set; }
        public DateTime? FechaVencimiento { get; set; }
        public string? Observacion { get; set; }
        public int? IdOperador { get; set; }
    }

    /// <summary>
    /// Request para activar/desactivar tarjeta
    /// </summary>
    public class CambiarEstadoTarjetaRequest
    {
        public int Id { get; set; }
        public bool Activa { get; set; }
    }

    /// <summary>
    /// Request para recargar saldo (efectivo=1 o tarjeta=2)
    /// </summary>
    public class RecargarTarjetaRequest
    {
        public string CodigoTarjeta { get; set; } = string.Empty;
        public decimal Monto { get; set; }
        public int MetodoPago { get; set; } = 1;
        public int? IdOperador { get; set; }
        public string? IdDispositivo { get; set; }
    }

    /// <summary>
    /// Request de entrada con tarjeta recargable (barrera)
    /// </summary>
    public class EntradaTarjetaRecargableRequest
    {
        public string CodigoTarjeta { get; set; } = string.Empty;
        public string Usuario { get; set; } = string.Empty;
        public int IdOperador { get; set; }
        public string IdDispositivo { get; set; } = string.Empty;
    }

    // ============ Responses ============

    /// <summary>
    /// Response genérica de operaciones sobre tarjetas
    /// </summary>
    public class TarjetaRecargableResponse
    {
        public bool Exitoso { get; set; }
        public string Mensaje { get; set; } = string.Empty;
        public int? Id { get; set; }
        public string? CodigoTarjeta { get; set; }
        public decimal? Saldo { get; set; }
    }

    /// <summary>
    /// Response de recarga de saldo
    /// </summary>
    public class RecargarTarjetaResponse
    {
        public bool Exitoso { get; set; }
        public string Mensaje { get; set; } = string.Empty;
        public decimal? SaldoAnterior { get; set; }
        public decimal? SaldoNuevo { get; set; }
    }

    /// <summary>
    /// Response de consulta de saldo (para estaciones de pago)
    /// </summary>
    public class SaldoTarjetaResponse
    {
        public bool Exitoso { get; set; }
        public string Mensaje { get; set; } = string.Empty;
        public int? Id { get; set; }
        public string? CodigoTarjeta { get; set; }
        public string? NombreTitular { get; set; }
        public string? Nivel { get; set; }
        public decimal? Saldo { get; set; }
        public DateTime? FechaVencimiento { get; set; }
        public bool? Activa { get; set; }
        public bool? Vencida { get; set; }
        public bool? DentroAhora { get; set; }
    }

    /// <summary>
    /// Response de validación de entrada (barrera)
    /// </summary>
    public class ValidarTarjetaRecargableResponse
    {
        public bool Exitoso { get; set; }
        public string? MotivoRechazo { get; set; }
        public string? NombreTitular { get; set; }
        public string? NombreCuenta { get; set; }
        public string? Nivel { get; set; }
        public decimal? Saldo { get; set; }
    }
}
