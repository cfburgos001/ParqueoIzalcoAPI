using ParqueoIzalcoAPI.Models;
using Microsoft.Data.SqlClient;
using System.Data;

namespace ParqueoIzalcoAPI.Services
{
    public interface IDispositivosService
    {
        Task<List<DispositivoItem>> ListarDispositivosAsync();
        Task<DispositivoResponse> ActualizarConfigDispositivoAsync(ActualizarConfigDispositivoRequest request);
        Task<List<PermisoAppItem>> ListarPermisosAppAsync();
        Task<DispositivoResponse> ActualizarPermisoAppAsync(ActualizarPermisoAppRequest request);
    }

    public class DispositivosService : IDispositivosService
    {
        private readonly IDatabaseService _db;
        private readonly ILogger<DispositivosService> _logger;

        public DispositivosService(IDatabaseService db, ILogger<DispositivosService> logger)
        {
            _db = db;
            _logger = logger;
        }

        /// <summary>
        /// Lista los dispositivos del sitio con capacidades y MAC de impresora.
        /// Las columnas nuevas se leen tolerantes por si el sitio no aplicó el ALTER.
        /// </summary>
        public async Task<List<DispositivoItem>> ListarDispositivosAsync()
        {
            try
            {
                var dt = await _db.ExecuteQueryAsync("EXEC IOT_sp_ListarDispositivos");
                var lista = new List<DispositivoItem>();
                var tieneFlags = dt.Columns.Contains("PermiteEntrada");

                foreach (DataRow row in dt.Rows)
                {
                    lista.Add(new DispositivoItem
                    {
                        Id = Convert.ToInt32(row["Id"]),
                        IdDispositivo = row["IdDispositivo"]?.ToString() ?? "",
                        NombreDispositivo = row["NombreDispositivo"]?.ToString() ?? "",
                        TipoDispositivo = row["TipoDispositivo"]?.ToString() ?? "",
                        MacAddress = row["MacAddress"] == DBNull.Value ? null : row["MacAddress"].ToString(),
                        Activo = Convert.ToBoolean(row["Activo"]),
                        FechaRegistro = Convert.ToDateTime(row["FechaRegistro"]),
                        IdNumerico = ColIntNulo(row, "IdNumerico"),
                        IdEntryDevice = ColIntNulo(row, "IdEntryDevice"),
                        IdExitDevice = ColIntNulo(row, "IdExitDevice"),
                        MacImpresora = ColStringNulo(row, "MacImpresora"),
                        PermiteEntrada = tieneFlags && Convert.ToBoolean(row["PermiteEntrada"]),
                        PermiteSalida = tieneFlags && Convert.ToBoolean(row["PermiteSalida"]),
                        PermiteCobro = tieneFlags && Convert.ToBoolean(row["PermiteCobro"]),
                        PermiteRecarga = tieneFlags && Convert.ToBoolean(row["PermiteRecarga"]),
                        PermiteReimpresion = tieneFlags && Convert.ToBoolean(row["PermiteReimpresion"]),
                        PermiteTicketPerdido = tieneFlags && Convert.ToBoolean(row["PermiteTicketPerdido"]),
                        PermiteCortes = tieneFlags && Convert.ToBoolean(row["PermiteCortes"])
                    });
                }

                return lista;
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "Error al listar dispositivos");
                return new List<DispositivoItem>();
            }
        }

        /// <summary>
        /// Persiste MAC de impresora + flags de capacidades del dispositivo.
        /// </summary>
        public async Task<DispositivoResponse> ActualizarConfigDispositivoAsync(ActualizarConfigDispositivoRequest request)
        {
            try
            {
                var parameters = new SqlParameter[]
                {
                    new SqlParameter("@IdDispositivo", request.IdDispositivo),
                    new SqlParameter("@MacImpresora", (object?)request.MacImpresora ?? DBNull.Value),
                    new SqlParameter("@PermiteEntrada", (object?)request.PermiteEntrada ?? DBNull.Value),
                    new SqlParameter("@PermiteSalida", (object?)request.PermiteSalida ?? DBNull.Value),
                    new SqlParameter("@PermiteCobro", (object?)request.PermiteCobro ?? DBNull.Value),
                    new SqlParameter("@PermiteRecarga", (object?)request.PermiteRecarga ?? DBNull.Value),
                    new SqlParameter("@PermiteReimpresion", (object?)request.PermiteReimpresion ?? DBNull.Value),
                    new SqlParameter("@PermiteTicketPerdido", (object?)request.PermiteTicketPerdido ?? DBNull.Value),
                    new SqlParameter("@PermiteCortes", (object?)request.PermiteCortes ?? DBNull.Value)
                };

                var dt = await _db.ExecuteQueryAsync(
                    "EXEC IOT_sp_ActualizarConfigDispositivo @IdDispositivo, @MacImpresora, @PermiteEntrada, @PermiteSalida, @PermiteCobro, @PermiteRecarga, @PermiteReimpresion, @PermiteTicketPerdido, @PermiteCortes",
                    parameters);

                if (dt.Rows.Count > 0)
                {
                    return new DispositivoResponse
                    {
                        Exitoso = Convert.ToBoolean(dt.Rows[0]["Exitoso"]),
                        Mensaje = dt.Rows[0]["Mensaje"]?.ToString() ?? ""
                    };
                }
                return new DispositivoResponse { Exitoso = false, Mensaje = "Sin respuesta de la BD" };
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "Error al actualizar config del dispositivo - {Id}", request.IdDispositivo);
                return new DispositivoResponse { Exitoso = false, Mensaje = $"Error: {ex.Message}" };
            }
        }

        /// <summary>
        /// Matriz de permisos por rol (IOT_PermisosApp).
        /// </summary>
        public async Task<List<PermisoAppItem>> ListarPermisosAppAsync()
        {
            try
            {
                var dt = await _db.ExecuteQueryAsync("EXEC IOT_sp_ObtenerPermisosApp");
                var lista = new List<PermisoAppItem>();

                foreach (DataRow row in dt.Rows)
                {
                    lista.Add(new PermisoAppItem
                    {
                        Accion = row["Accion"]?.ToString() ?? "",
                        Descripcion = row["Descripcion"]?.ToString() ?? "",
                        PermiteOperador = Convert.ToBoolean(row["PermiteOperador"]),
                        PermiteCaja = Convert.ToBoolean(row["PermiteCaja"]),
                        PermiteAdmin = Convert.ToBoolean(row["PermiteAdmin"])
                    });
                }

                return lista;
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "Error al listar permisos de la app");
                return new List<PermisoAppItem>();
            }
        }

        /// <summary>
        /// Actualiza una fila de la matriz de permisos (admin nunca se toca).
        /// </summary>
        public async Task<DispositivoResponse> ActualizarPermisoAppAsync(ActualizarPermisoAppRequest request)
        {
            try
            {
                var parameters = new SqlParameter[]
                {
                    new SqlParameter("@Accion", request.Accion),
                    new SqlParameter("@PermiteOperador", (object?)request.PermiteOperador ?? DBNull.Value),
                    new SqlParameter("@PermiteCaja", (object?)request.PermiteCaja ?? DBNull.Value)
                };

                var dt = await _db.ExecuteQueryAsync(
                    "EXEC IOT_sp_ActualizarPermisoApp @Accion, @PermiteOperador, @PermiteCaja",
                    parameters);

                if (dt.Rows.Count > 0)
                {
                    return new DispositivoResponse
                    {
                        Exitoso = Convert.ToBoolean(dt.Rows[0]["Exitoso"]),
                        Mensaje = dt.Rows[0]["Mensaje"]?.ToString() ?? ""
                    };
                }
                return new DispositivoResponse { Exitoso = false, Mensaje = "Sin respuesta de la BD" };
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "Error al actualizar permiso - {Accion}", request.Accion);
                return new DispositivoResponse { Exitoso = false, Mensaje = $"Error: {ex.Message}" };
            }
        }

        private static string? ColStringNulo(DataRow row, string col) =>
            row.Table.Columns.Contains(col) && row[col] != DBNull.Value ? row[col].ToString() : null;

        private static int? ColIntNulo(DataRow row, string col) =>
            row.Table.Columns.Contains(col) && row[col] != DBNull.Value ? Convert.ToInt32(row[col]) : null;
    }
}
