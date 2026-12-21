using ParqueoIzalcoAPI.Models;
using Microsoft.Data.SqlClient;
using System.Data;

namespace ParqueoIzalcoAPI.Services
{
    public interface IDescuentosService
    {
        Task<List<TipoDescuento>> ListarTiposDescuentosAsync(bool soloActivos = true);
        Task<DescuentoResponse> CrearTipoDescuentoAsync(CrearTipoDescuentoRequest request);
        Task<DescuentoResponse> ActualizarTipoDescuentoAsync(ActualizarTipoDescuentoRequest request);
        Task<AplicarDescuentoResponse> AplicarDescuentoAsync(AplicarDescuentoRequest request);
        Task<QuitarDescuentoResponse> QuitarDescuentoAsync(QuitarDescuentoRequest request);
    }

    public class DescuentosService : IDescuentosService
    {
        private readonly IDatabaseService _db;
        private readonly ILogger<DescuentosService> _logger;

        public DescuentosService(IDatabaseService db, ILogger<DescuentosService> logger)
        {
            _db = db;
            _logger = logger;
        }

        /// <summary>
        /// Lista el catálogo de tipos de descuento
        /// </summary>
        public async Task<List<TipoDescuento>> ListarTiposDescuentosAsync(bool soloActivos = true)
        {
            try
            {
                var parameters = new SqlParameter[]
                {
                    new SqlParameter("@SoloActivos", soloActivos)
                };

                var dt = await _db.ExecuteQueryAsync("EXEC IOT_sp_ListarTiposDescuentos @SoloActivos", parameters);
                var lista = new List<TipoDescuento>();

                foreach (DataRow row in dt.Rows)
                {
                    lista.Add(new TipoDescuento
                    {
                        Id = Convert.ToInt32(row["Id"]),
                        Codigo = row["Codigo"]?.ToString() ?? "",
                        TipoDescuentoNombre = row["TipoDescuento"]?.ToString() ?? "",
                        Valor = Convert.ToDecimal(row["Valor"]),
                        Descripcion = row["Descripcion"] == DBNull.Value ? null : row["Descripcion"].ToString(),
                        Activo = Convert.ToBoolean(row["Activo"]),
                        FechaCreacion = Convert.ToDateTime(row["FechaCreacion"]),
                        FechaModificacion = row["FechaModificacion"] == DBNull.Value ? null : Convert.ToDateTime(row["FechaModificacion"]),
                        UsuarioModificacion = row["UsuarioModificacion"] == DBNull.Value ? null : row["UsuarioModificacion"].ToString()
                    });
                }

                return lista;
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "Error al listar tipos de descuento");
                return new List<TipoDescuento>();
            }
        }

        /// <summary>
        /// Crea un nuevo tipo de descuento en el catálogo
        /// </summary>
        public async Task<DescuentoResponse> CrearTipoDescuentoAsync(CrearTipoDescuentoRequest request)
        {
            try
            {
                var parameters = new SqlParameter[]
                {
                    new SqlParameter("@Codigo", request.Codigo),
                    new SqlParameter("@TipoDescuento", request.TipoDescuento),
                    new SqlParameter("@Valor", request.Valor),
                    new SqlParameter("@Descripcion", (object?)request.Descripcion ?? DBNull.Value),
                    new SqlParameter("@Usuario", (object?)request.Usuario ?? DBNull.Value)
                };

                var dt = await _db.ExecuteQueryAsync(
                    "EXEC IOT_sp_CrearTipoDescuento @Codigo, @TipoDescuento, @Valor, @Descripcion, @Usuario",
                    parameters);

                if (dt.Rows.Count > 0)
                {
                    var row = dt.Rows[0];
                    var exitoso = Convert.ToBoolean(row["Exitoso"]);

                    if (exitoso)
                        _logger.LogInformation("✓ Descuento creado - Código: {Codigo}, Tipo: {Tipo}, Valor: {Valor}",
                            request.Codigo, request.TipoDescuento, request.Valor);

                    return new DescuentoResponse
                    {
                        Exitoso = exitoso,
                        Mensaje = row["Mensaje"]?.ToString() ?? "",
                        Id = row["Id"] != DBNull.Value ? Convert.ToInt32(row["Id"]) : null
                    };
                }

                return new DescuentoResponse { Exitoso = false, Mensaje = "No se obtuvo respuesta del procedimiento" };
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "Error al crear tipo de descuento - Código: {Codigo}", request.Codigo);
                return new DescuentoResponse { Exitoso = false, Mensaje = $"Error: {ex.Message}" };
            }
        }

        /// <summary>
        /// Actualiza un tipo de descuento del catálogo
        /// </summary>
        public async Task<DescuentoResponse> ActualizarTipoDescuentoAsync(ActualizarTipoDescuentoRequest request)
        {
            try
            {
                var parameters = new SqlParameter[]
                {
                    new SqlParameter("@Id", request.Id),
                    new SqlParameter("@Codigo", request.Codigo),
                    new SqlParameter("@TipoDescuento", request.TipoDescuento),
                    new SqlParameter("@Valor", request.Valor),
                    new SqlParameter("@Descripcion", (object?)request.Descripcion ?? DBNull.Value),
                    new SqlParameter("@Activo", request.Activo),
                    new SqlParameter("@Usuario", (object?)request.Usuario ?? DBNull.Value)
                };

                var dt = await _db.ExecuteQueryAsync(
                    "EXEC IOT_sp_ActualizarTipoDescuento @Id, @Codigo, @TipoDescuento, @Valor, @Descripcion, @Activo, @Usuario",
                    parameters);

                if (dt.Rows.Count > 0)
                {
                    var row = dt.Rows[0];
                    var exitoso = Convert.ToBoolean(row["Exitoso"]);

                    if (exitoso)
                        _logger.LogInformation("✓ Descuento actualizado - Id: {Id}, Código: {Codigo}", request.Id, request.Codigo);

                    return new DescuentoResponse
                    {
                        Exitoso = exitoso,
                        Mensaje = row["Mensaje"]?.ToString() ?? "",
                        Id = request.Id
                    };
                }

                return new DescuentoResponse { Exitoso = false, Mensaje = "No se obtuvo respuesta del procedimiento" };
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "Error al actualizar tipo de descuento - Id: {Id}", request.Id);
                return new DescuentoResponse { Exitoso = false, Mensaje = $"Error: {ex.Message}" };
            }
        }

        /// <summary>
        /// Aplica un descuento a un ticket por placa (ticket DENTRO y sin pago)
        /// </summary>
        public async Task<AplicarDescuentoResponse> AplicarDescuentoAsync(AplicarDescuentoRequest request)
        {
            try
            {
                var parameters = new SqlParameter[]
                {
                    new SqlParameter("@Placa", request.Placa),
                    new SqlParameter("@CodigoDescuento", request.CodigoDescuento),
                    new SqlParameter("@IdOperador", (object?)request.IdOperador ?? DBNull.Value),
                    new SqlParameter("@NombreOperador", (object?)request.NombreOperador ?? DBNull.Value),
                    new SqlParameter("@IdDispositivo", (object?)request.IdDispositivo ?? DBNull.Value)
                };

                var dt = await _db.ExecuteQueryAsync(
                    "EXEC IOT_sp_AplicarDescuento @Placa, @CodigoDescuento, @IdOperador, @NombreOperador, @IdDispositivo",
                    parameters);

                if (dt.Rows.Count > 0)
                {
                    var row = dt.Rows[0];
                    var exitoso = Convert.ToBoolean(row["Exitoso"]);

                    if (exitoso)
                        _logger.LogInformation("✓ Descuento aplicado - Placa: {Placa}, Código: {Codigo}, Ticket: {Id}",
                            request.Placa, request.CodigoDescuento, row["IdVehiculo"]);
                    else
                        _logger.LogWarning("Descuento no aplicado - Placa: {Placa}, Motivo: {Motivo}",
                            request.Placa, row["Mensaje"]);

                    return new AplicarDescuentoResponse
                    {
                        Exitoso = exitoso,
                        Mensaje = row["Mensaje"]?.ToString() ?? "",
                        IdVehiculo = row["IdVehiculo"] != DBNull.Value ? Convert.ToInt32(row["IdVehiculo"]) : null,
                        DescuentoAnterior = row["DescuentoAnterior"]?.ToString(),
                        DescuentoAplicado = row["DescuentoAplicado"]?.ToString(),
                        TipoDescuento = row["TipoDescuento"]?.ToString(),
                        ValorDescuento = row["ValorDescuento"] != DBNull.Value ? Convert.ToDecimal(row["ValorDescuento"]) : null
                    };
                }

                return new AplicarDescuentoResponse { Exitoso = false, Mensaje = "No se obtuvo respuesta del procedimiento" };
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "Error al aplicar descuento - Placa: {Placa}", request.Placa);
                return new AplicarDescuentoResponse { Exitoso = false, Mensaje = $"Error: {ex.Message}" };
            }
        }

        /// <summary>
        /// Quita el descuento aplicado a un ticket por placa
        /// </summary>
        public async Task<QuitarDescuentoResponse> QuitarDescuentoAsync(QuitarDescuentoRequest request)
        {
            try
            {
                var parameters = new SqlParameter[]
                {
                    new SqlParameter("@Placa", request.Placa),
                    new SqlParameter("@IdOperador", (object?)request.IdOperador ?? DBNull.Value),
                    new SqlParameter("@NombreOperador", (object?)request.NombreOperador ?? DBNull.Value),
                    new SqlParameter("@IdDispositivo", (object?)request.IdDispositivo ?? DBNull.Value)
                };

                var dt = await _db.ExecuteQueryAsync(
                    "EXEC IOT_sp_QuitarDescuento @Placa, @IdOperador, @NombreOperador, @IdDispositivo",
                    parameters);

                if (dt.Rows.Count > 0)
                {
                    var row = dt.Rows[0];
                    var exitoso = Convert.ToBoolean(row["Exitoso"]);

                    if (exitoso)
                        _logger.LogInformation("✓ Descuento removido - Placa: {Placa}, Código: {Codigo}",
                            request.Placa, row["DescuentoRemovido"]);

                    return new QuitarDescuentoResponse
                    {
                        Exitoso = exitoso,
                        Mensaje = row["Mensaje"]?.ToString() ?? "",
                        IdVehiculo = row["IdVehiculo"] != DBNull.Value ? Convert.ToInt32(row["IdVehiculo"]) : null,
                        DescuentoRemovido = row["DescuentoRemovido"]?.ToString()
                    };
                }

                return new QuitarDescuentoResponse { Exitoso = false, Mensaje = "No se obtuvo respuesta del procedimiento" };
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "Error al quitar descuento - Placa: {Placa}", request.Placa);
                return new QuitarDescuentoResponse { Exitoso = false, Mensaje = $"Error: {ex.Message}" };
            }
        }
    }
}
