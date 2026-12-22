namespace ParqueoIzalcoAPI.Models
{
    /// <summary>
    /// Fila del historial de IOT_AperturaCierre (aperturas, cierres y
    /// reportes X registrados por dispositivo/operador).
    /// </summary>
    public class CierreItem
    {
        public int Id { get; set; }
        public string TipoOperacion { get; set; } = "";   // APERTURA | CIERRE | REPORTE_X
        public DateTime FechaOperacion { get; set; }
        public int IdOperador { get; set; }
        public string NombreOperador { get; set; } = "";
        public string IdDispositivo { get; set; } = "";
        public decimal? MontoTotalCobrado { get; set; }
        public int? CantidadVehiculos { get; set; }
        public int? VehiculosDentro { get; set; }
        public decimal? MontoRecargas { get; set; }
        public int? CantidadRecargas { get; set; }
        /// <summary>1 = apertura sin cierre posterior (turno abierto).</summary>
        public bool TurnoAbierto { get; set; }
    }

    /// <summary>
    /// Resultado de IOT_sp_GenerarReporteX: resumen del turno abierto
    /// de un dispositivo (tickets + recargas de tarjeta).
    /// </summary>
    public class ReporteXItem
    {
        public bool Exitoso { get; set; }
        public string Mensaje { get; set; } = "";
        public int Id { get; set; }
        public DateTime? FechaOperacion { get; set; }
        public DateTime? FechaApertura { get; set; }
        public decimal MontoTotal { get; set; }
        public int CantidadVehiculos { get; set; }
        public int VehiculosDentro { get; set; }
        public string? VehiculosDetalle { get; set; }     // JSON del SP
        public int CantidadRecargas { get; set; }
        public decimal MontoRecargasEfectivo { get; set; }
        public decimal MontoRecargasTarjeta { get; set; }
        public decimal MontoRecargas { get; set; }
    }

    /// <summary>Petición de Reporte X desde el portal.</summary>
    public class ReporteXRequest
    {
        public int IdOperador { get; set; }
        public string? NombreOperador { get; set; }
        public string IdDispositivo { get; set; } = "";
    }
}
