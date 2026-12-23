using ParqueoIzalcoAPI.Models;
using Microsoft.Data.SqlClient;
using System.Data;

namespace ParqueoIzalcoAPI.Services
{
    public interface ICierresService
    {
        Task<List<CierreItem>> ListarCierresAsync(DateTime? desde, DateTime? hasta, string? idDispositivo);
        Task<ReporteXItem> GenerarReporteXAsync(int idOperador, string nombreOperador, string idDispositivo);
        Task<ReporteXItem> RegistrarCierreAsync(int idOperador, string nombreOperador, string idDispositivo);
    }

    public class CierresService : ICierresService
    {
        private readonly IDatabaseService _db;
        private readonly ILogger<CierresService> _logger;

        public CierresService(IDatabaseService db, ILogger<CierresService> logger)
        {
            _db = db;
            _logger = logger;
        }

        /// <summary>
        /// Historial de aperturas/cierres/reportes X con filtros opcionales.
        /// </summary>
        public async Task<List<CierreItem>> ListarCierresAsync(DateTime? desde, DateTime? hasta, string? idDispositivo)
        {
            try
            {
                var parameters = new SqlParameter[]
                {
                    new SqlParameter("@FechaDesde", (object?)desde ?? DBNull.Value),
                    new SqlParameter("@FechaHasta", (object?)hasta ?? DBNull.Value),
                    new SqlParameter("@IdDispositivo", (object?)idDispositivo ?? DBNull.Value)
                };

                var dt = await _db.ExecuteQueryAsync(
                    "EXEC IOT_sp_ListarCierres @FechaDesde, @FechaHasta, @IdDispositivo", parameters);
                var lista = new List<CierreItem>();
                var tieneRecargas = dt.Columns.Contains("MontoRecargas");

                foreach (DataRow row in dt.Rows)
                {
                    lista.Add(new CierreItem
                    {
                        Id = Convert.ToInt32(row["Id"]),
                        TipoOperacion = row["TipoOperacion"]?.ToString() ?? "",
                        FechaOperacion = Convert.ToDateTime(row["FechaOperacion"]),
                        IdOperador = row["IdOperador"] == DBNull.Value ? 0 : Convert.ToInt32(row["IdOperador"]),
                        NombreOperador = row["NombreOperador"]?.ToString() ?? "",
                        IdDispositivo = row["IdDispositivo"]?.ToString() ?? "",
                        MontoTotalCobrado = row["MontoTotalCobrado"] == DBNull.Value ? null : Convert.ToDecimal(row["MontoTotalCobrado"]),
                        CantidadVehiculos = row["CantidadVehiculos"] == DBNull.Value ? null : Convert.ToInt32(row["CantidadVehiculos"]),
                        VehiculosDentro = row["VehiculosDentro"] == DBNull.Value ? null : Convert.ToInt32(row["VehiculosDentro"]),
                        MontoRecargas = tieneRecargas && row["MontoRecargas"] != DBNull.Value ? Convert.ToDecimal(row["MontoRecargas"]) : null,
                        CantidadRecargas = tieneRecargas && row["CantidadRecargas"] != DBNull.Value ? Convert.ToInt32(row["CantidadRecargas"]) : null,
                        TurnoAbierto = dt.Columns.Contains("TurnoAbierto") && Convert.ToBoolean(row["TurnoAbierto"])
                    });
                }

                return lista;
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "Error al listar cierres");
                return new List<CierreItem>();
            }
        }

        /// <summary>
        /// Genera el Reporte X del turno abierto de un dispositivo.
        /// Registra la fila REPORTE_X en IOT_AperturaCierre (auditoría).
        /// </summary>
        public async Task<ReporteXItem> GenerarReporteXAsync(int idOperador, string nombreOperador, string idDispositivo)
        {
            return await EjecutarResumenTurnoAsync(
                "IOT_sp_GenerarReporteX", idOperador, nombreOperador, idDispositivo);
        }

        /// <summary>
        /// Registra el CIERRE del turno abierto de un dispositivo
        /// (inserta la fila CIERRE que sella el turno).
        /// </summary>
        public async Task<ReporteXItem> RegistrarCierreAsync(int idOperador, string nombreOperador, string idDispositivo)
        {
            return await EjecutarResumenTurnoAsync(
                "IOT_sp_RegistrarCierre", idOperador, nombreOperador, idDispositivo);
        }

        /// <summary>
        /// Ejecuta un SP de resumen de turno (GenerarReporteX o RegistrarCierre —
        /// ambos devuelven el mismo resultset Exitoso/Mensaje/totales).
        /// </summary>
        private async Task<ReporteXItem> EjecutarResumenTurnoAsync(
            string nombreSp, int idOperador, string nombreOperador, string idDispositivo)
        {
            try
            {
                var parameters = new SqlParameter[]
                {
                    new SqlParameter("@IdOperador", idOperador),
                    new SqlParameter("@NombreOperador", nombreOperador),
                    new SqlParameter("@IdDispositivo", idDispositivo)
                };

                var dt = await _db.ExecuteQueryAsync(
                    $"EXEC {nombreSp} @IdOperador, @NombreOperador, @IdDispositivo", parameters);

                if (dt.Rows.Count == 0)
                {
                    return new ReporteXItem { Exitoso = false, Mensaje = "Sin respuesta de la BD" };
                }

                var row = dt.Rows[0];
                return new ReporteXItem
                {
                    Exitoso = Convert.ToBoolean(row["Exitoso"]),
                    Mensaje = row["Mensaje"]?.ToString() ?? "",
                    Id = row.Table.Columns.Contains("Id") && row["Id"] != DBNull.Value ? Convert.ToInt32(row["Id"]) : 0,
                    FechaOperacion = row.Table.Columns.Contains("FechaOperacion") && row["FechaOperacion"] != DBNull.Value ? Convert.ToDateTime(row["FechaOperacion"]) : null,
                    FechaApertura = row.Table.Columns.Contains("FechaApertura") && row["FechaApertura"] != DBNull.Value ? Convert.ToDateTime(row["FechaApertura"]) : null,
                    MontoTotal = row.Table.Columns.Contains("MontoTotal") && row["MontoTotal"] != DBNull.Value ? Convert.ToDecimal(row["MontoTotal"]) : 0,
                    CantidadVehiculos = row.Table.Columns.Contains("CantidadVehiculos") && row["CantidadVehiculos"] != DBNull.Value ? Convert.ToInt32(row["CantidadVehiculos"]) : 0,
                    VehiculosDentro = row.Table.Columns.Contains("VehiculosDentro") && row["VehiculosDentro"] != DBNull.Value ? Convert.ToInt32(row["VehiculosDentro"]) : 0,
                    VehiculosDetalle = row.Table.Columns.Contains("VehiculosDetalle") && row["VehiculosDetalle"] != DBNull.Value ? row["VehiculosDetalle"].ToString() : null,
                    CantidadRecargas = row.Table.Columns.Contains("CantidadRecargas") && row["CantidadRecargas"] != DBNull.Value ? Convert.ToInt32(row["CantidadRecargas"]) : 0,
                    MontoRecargasEfectivo = row.Table.Columns.Contains("MontoRecargasEfectivo") && row["MontoRecargasEfectivo"] != DBNull.Value ? Convert.ToDecimal(row["MontoRecargasEfectivo"]) : 0,
                    MontoRecargasTarjeta = row.Table.Columns.Contains("MontoRecargasTarjeta") && row["MontoRecargasTarjeta"] != DBNull.Value ? Convert.ToDecimal(row["MontoRecargasTarjeta"]) : 0,
                    MontoRecargas = row.Table.Columns.Contains("MontoRecargas") && row["MontoRecargas"] != DBNull.Value ? Convert.ToDecimal(row["MontoRecargas"]) : 0
                };
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "Error en {SP} - {Dispositivo}", nombreSp, idDispositivo);
                return new ReporteXItem { Exitoso = false, Mensaje = $"Error: {ex.Message}" };
            }
        }
    }
}
