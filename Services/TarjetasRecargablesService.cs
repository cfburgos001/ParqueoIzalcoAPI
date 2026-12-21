using ParqueoIzalcoAPI.Models;
using Microsoft.Data.SqlClient;
using System.Data;

namespace ParqueoIzalcoAPI.Services
{
    public interface ITarjetasRecargablesService
    {
        // Catálogo de niveles
        Task<List<NivelTarjetaRecargable>> ListarNivelesAsync();

        // CRUD
        Task<List<TarjetaRecargable>> ListarTarjetasAsync(bool soloActivas = false, string? busqueda = null);
        Task<TarjetaRecargable?> ObtenerTarjetaAsync(string codigoTarjeta);
        Task<TarjetaRecargableResponse> CrearTarjetaAsync(CrearTarjetaRecargableRequest request);
        Task<TarjetaRecargableResponse> ActualizarTarjetaAsync(ActualizarTarjetaRecargableRequest request);
        Task<TarjetaRecargableResponse> CambiarEstadoAsync(int id, bool activa);

        // Saldo
        Task<RecargarTarjetaResponse> RecargarAsync(RecargarTarjetaRequest request);
        Task<SaldoTarjetaResponse> ConsultarSaldoAsync(string codigoTarjeta);
        Task<List<MovimientoTarjeta>> ListarMovimientosAsync(string? codigoTarjeta = null,
            DateTime? fechaInicio = null, DateTime? fechaFin = null, int top = 200);

        // Entrada por barrera
        Task<ValidarTarjetaRecargableResponse> ValidarTarjetaAsync(string codigoTarjeta);
        Task<RegistrarEntradaTarjetaResponse> RegistrarEntradaAsync(EntradaTarjetaRecargableRequest request);
    }

    public class TarjetasRecargablesService : ITarjetasRecargablesService
    {
        private readonly IDatabaseService _db;
        private readonly ILogger<TarjetasRecargablesService> _logger;

        public TarjetasRecargablesService(IDatabaseService db, ILogger<TarjetasRecargablesService> logger)
        {
            _db = db;
            _logger = logger;
        }

        // =============================================
        // NIVELES
        // =============================================

        public async Task<List<NivelTarjetaRecargable>> ListarNivelesAsync()
        {
            var dt = await _db.ExecuteQueryAsync("EXEC IOT_sp_ListarNivelesTarjeta @SoloActivos",
                new SqlParameter[] { new SqlParameter("@SoloActivos", 1) });

            var lista = new List<NivelTarjetaRecargable>();
            foreach (DataRow row in dt.Rows)
            {
                lista.Add(new NivelTarjetaRecargable
                {
                    Id = Convert.ToInt32(row["Id"]),
                    Nombre = row["Nombre"]?.ToString() ?? "",
                    Descripcion = row["Descripcion"]?.ToString(),
                    Activa = Convert.ToBoolean(row["Activa"])
                });
            }
            return lista;
        }

        // =============================================
        // CRUD
        // =============================================

        /// <summary>
        /// Lista tarjetas recargables con cuenta, nivel y sesión activa.
        /// </summary>
        public async Task<List<TarjetaRecargable>> ListarTarjetasAsync(bool soloActivas = false, string? busqueda = null)
        {
            var dt = await _db.ExecuteQueryAsync(
                "EXEC IOT_sp_ListarTarjetasRecargables @SoloActivas, @Busqueda",
                new SqlParameter[]
                {
                    new SqlParameter("@SoloActivas", soloActivas ? 1 : 0),
                    new SqlParameter("@Busqueda", (object?)busqueda ?? DBNull.Value)
                });

            var lista = new List<TarjetaRecargable>();
            foreach (DataRow row in dt.Rows) lista.Add(MapearTarjeta(row));
            return lista;
        }

        /// <summary>
        /// Detalle de una tarjeta por su código.
        /// </summary>
        public async Task<TarjetaRecargable?> ObtenerTarjetaAsync(string codigoTarjeta)
        {
            var dt = await _db.ExecuteQueryAsync(
                "EXEC IOT_sp_ObtenerTarjetaRecargable @CodigoTarjeta",
                new SqlParameter[] { new SqlParameter("@CodigoTarjeta", codigoTarjeta) });

            if (dt.Rows.Count == 0) return null;
            return MapearTarjeta(dt.Rows[0]);
        }

        private static TarjetaRecargable MapearTarjeta(DataRow row) => new TarjetaRecargable
        {
            Id = Convert.ToInt32(row["Id"]),
            CodigoTarjeta = row["CodigoTarjeta"]?.ToString() ?? "",
            NombreTitular = row["NombreTitular"]?.ToString() ?? "",
            IdentificacionTitular = row["IdentificacionTitular"]?.ToString() ?? "",
            TelefonoTitular = row["TelefonoTitular"]?.ToString() ?? "",
            IdCuenta = row["IdCuenta"] != DBNull.Value ? Convert.ToInt32(row["IdCuenta"]) : null,
            NombreCuenta = row["NombreCuenta"]?.ToString(),
            IdNivel = Convert.ToInt32(row["IdNivel"]),
            Nivel = row["Nivel"]?.ToString(),
            Saldo = Convert.ToDecimal(row["Saldo"]),
            FechaVencimiento = Convert.ToDateTime(row["FechaVencimiento"]),
            Activa = Convert.ToBoolean(row["Activa"]),
            FechaCreacion = row["FechaCreacion"] != DBNull.Value ? Convert.ToDateTime(row["FechaCreacion"]) : null,
            FechaModificacion = row.Table.Columns.Contains("FechaModificacion") && row["FechaModificacion"] != DBNull.Value
                ? Convert.ToDateTime(row["FechaModificacion"]) : null,
            Observacion = row["Observacion"]?.ToString(),
            DentroAhora = row.Table.Columns.Contains("DentroAhora") && row["DentroAhora"] != DBNull.Value
                && Convert.ToInt32(row["DentroAhora"]) == 1,
            FechaEntradaDentro = row.Table.Columns.Contains("FechaEntradaDentro") && row["FechaEntradaDentro"] != DBNull.Value
                ? Convert.ToDateTime(row["FechaEntradaDentro"]) : null
        };

        /// <summary>
        /// Crea una tarjeta recargable. Si SaldoInicial > 0 genera la
        /// recarga inicial con su método de pago en el ledger.
        /// </summary>
        public async Task<TarjetaRecargableResponse> CrearTarjetaAsync(CrearTarjetaRecargableRequest request)
        {
            try
            {
                var parameters = new SqlParameter[]
                {
                    new SqlParameter("@CodigoTarjeta", request.CodigoTarjeta),
                    new SqlParameter("@NombreTitular", request.NombreTitular),
                    new SqlParameter("@IdentificacionTitular", request.IdentificacionTitular),
                    new SqlParameter("@TelefonoTitular", request.TelefonoTitular),
                    new SqlParameter("@IdNivel", request.IdNivel),
                    new SqlParameter("@FechaVencimiento", request.FechaVencimiento),
                    new SqlParameter("@IdCuenta", (object?)request.IdCuenta ?? DBNull.Value),
                    new SqlParameter("@SaldoInicial", request.SaldoInicial),
                    new SqlParameter("@MetodoPago", request.MetodoPago),
                    new SqlParameter("@IdOperador", (object?)request.IdOperador ?? DBNull.Value),
                    new SqlParameter("@IdDispositivo", (object?)request.IdDispositivo ?? DBNull.Value),
                    new SqlParameter("@Observacion", (object?)request.Observacion ?? DBNull.Value)
                };

                var dt = await _db.ExecuteQueryAsync(
                    @"EXEC IOT_sp_CrearTarjetaRecargable
                        @CodigoTarjeta, @NombreTitular, @IdentificacionTitular, @TelefonoTitular,
                        @IdNivel, @FechaVencimiento, @IdCuenta, @SaldoInicial, @MetodoPago,
                        @IdOperador, @IdDispositivo, @Observacion",
                    parameters);

                var row = dt.Rows[0];
                var exitoso = Convert.ToBoolean(row["Exitoso"]);
                var mensaje = row["Mensaje"]?.ToString() ?? "";

                if (exitoso)
                    _logger.LogInformation("✓ Tarjeta recargable creada: {Codigo} saldo ${Saldo}",
                        request.CodigoTarjeta, request.SaldoInicial);
                else
                    _logger.LogWarning("⚠️ Tarjeta recargable no creada: {Codigo} - {Motivo}",
                        request.CodigoTarjeta, mensaje);

                return new TarjetaRecargableResponse
                {
                    Exitoso = exitoso,
                    Mensaje = mensaje,
                    Id = row["Id"] != DBNull.Value ? Convert.ToInt32(row["Id"]) : null,
                    CodigoTarjeta = row["CodigoTarjeta"]?.ToString(),
                    Saldo = row["Saldo"] != DBNull.Value ? Convert.ToDecimal(row["Saldo"]) : null
                };
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "Error al crear tarjeta recargable: {Codigo}", request.CodigoTarjeta);
                return new TarjetaRecargableResponse { Exitoso = false, Mensaje = $"Error: {ex.Message}" };
            }
        }

        /// <summary>
        /// Actualiza datos de la tarjeta (nunca el saldo — eso es Recargar).
        /// </summary>
        public async Task<TarjetaRecargableResponse> ActualizarTarjetaAsync(ActualizarTarjetaRecargableRequest request)
        {
            try
            {
                var parameters = new SqlParameter[]
                {
                    new SqlParameter("@Id", request.Id),
                    new SqlParameter("@NombreTitular", (object?)request.NombreTitular ?? DBNull.Value),
                    new SqlParameter("@IdentificacionTitular", (object?)request.IdentificacionTitular ?? DBNull.Value),
                    new SqlParameter("@TelefonoTitular", (object?)request.TelefonoTitular ?? DBNull.Value),
                    new SqlParameter("@IdCuenta", (object?)request.IdCuenta ?? DBNull.Value),
                    new SqlParameter("@IdNivel", (object?)request.IdNivel ?? DBNull.Value),
                    new SqlParameter("@FechaVencimiento", (object?)request.FechaVencimiento ?? DBNull.Value),
                    new SqlParameter("@Observacion", (object?)request.Observacion ?? DBNull.Value),
                    new SqlParameter("@IdOperador", (object?)request.IdOperador ?? DBNull.Value)
                };

                var dt = await _db.ExecuteQueryAsync(
                    @"EXEC IOT_sp_ActualizarTarjetaRecargable
                        @Id, @NombreTitular, @IdentificacionTitular, @TelefonoTitular,
                        @IdCuenta, @IdNivel, @FechaVencimiento, @Observacion, @IdOperador",
                    parameters);

                var row = dt.Rows[0];
                return new TarjetaRecargableResponse
                {
                    Exitoso = Convert.ToBoolean(row["Exitoso"]),
                    Mensaje = row["Mensaje"]?.ToString() ?? ""
                };
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "Error al actualizar tarjeta recargable #{Id}", request.Id);
                return new TarjetaRecargableResponse { Exitoso = false, Mensaje = $"Error: {ex.Message}" };
            }
        }

        /// <summary>
        /// Activa o desactiva una tarjeta recargable.
        /// </summary>
        public async Task<TarjetaRecargableResponse> CambiarEstadoAsync(int id, bool activa)
        {
            try
            {
                var dt = await _db.ExecuteQueryAsync(
                    "EXEC IOT_sp_CambiarEstadoTarjetaRecargable @Id, @Activa",
                    new SqlParameter[]
                    {
                        new SqlParameter("@Id", id),
                        new SqlParameter("@Activa", activa)
                    });

                var row = dt.Rows[0];
                return new TarjetaRecargableResponse
                {
                    Exitoso = Convert.ToBoolean(row["Exitoso"]),
                    Mensaje = row["Mensaje"]?.ToString() ?? ""
                };
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "Error al cambiar estado de tarjeta #{Id}", id);
                return new TarjetaRecargableResponse { Exitoso = false, Mensaje = $"Error: {ex.Message}" };
            }
        }

        // =============================================
        // SALDO
        // =============================================

        /// <summary>
        /// Recarga saldo a una tarjeta (efectivo=1, tarjeta=2).
        /// Registra el movimiento con método de pago para el corte de caja.
        /// </summary>
        public async Task<RecargarTarjetaResponse> RecargarAsync(RecargarTarjetaRequest request)
        {
            try
            {
                var dt = await _db.ExecuteQueryAsync(
                    "EXEC IOT_sp_RecargarTarjeta @CodigoTarjeta, @Monto, @MetodoPago, @IdOperador, @IdDispositivo",
                    new SqlParameter[]
                    {
                        new SqlParameter("@CodigoTarjeta", request.CodigoTarjeta),
                        new SqlParameter("@Monto", request.Monto),
                        new SqlParameter("@MetodoPago", request.MetodoPago),
                        new SqlParameter("@IdOperador", (object?)request.IdOperador ?? DBNull.Value),
                        new SqlParameter("@IdDispositivo", (object?)request.IdDispositivo ?? DBNull.Value)
                    });

                var row = dt.Rows[0];
                var exitoso = Convert.ToBoolean(row["Exitoso"]);

                if (exitoso)
                    _logger.LogInformation("✓ Recarga ${Monto} en {Codigo} (método {Metodo})",
                        request.Monto, request.CodigoTarjeta, request.MetodoPago);
                else
                    _logger.LogWarning("⚠️ Recarga rechazada en {Codigo}: {Motivo}",
                        request.CodigoTarjeta, row["Mensaje"]?.ToString());

                return new RecargarTarjetaResponse
                {
                    Exitoso = exitoso,
                    Mensaje = row["Mensaje"]?.ToString() ?? "",
                    SaldoAnterior = row["SaldoAnterior"] != DBNull.Value ? Convert.ToDecimal(row["SaldoAnterior"]) : null,
                    SaldoNuevo = row["SaldoNuevo"] != DBNull.Value ? Convert.ToDecimal(row["SaldoNuevo"]) : null
                };
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "Error al recargar tarjeta {Codigo}", request.CodigoTarjeta);
                return new RecargarTarjetaResponse { Exitoso = false, Mensaje = $"Error: {ex.Message}" };
            }
        }

        /// <summary>
        /// Consulta el saldo disponible de una tarjeta (estaciones de pago).
        /// </summary>
        public async Task<SaldoTarjetaResponse> ConsultarSaldoAsync(string codigoTarjeta)
        {
            try
            {
                var dt = await _db.ExecuteQueryAsync(
                    "EXEC IOT_sp_ConsultarSaldoTarjeta @CodigoTarjeta",
                    new SqlParameter[] { new SqlParameter("@CodigoTarjeta", codigoTarjeta) });

                if (dt.Rows.Count == 0)
                    return new SaldoTarjetaResponse { Exitoso = false, Mensaje = "La tarjeta recargable no existe" };

                var row = dt.Rows[0];
                return new SaldoTarjetaResponse
                {
                    Exitoso = true,
                    Mensaje = "OK",
                    Id = Convert.ToInt32(row["Id"]),
                    CodigoTarjeta = row["CodigoTarjeta"]?.ToString(),
                    NombreTitular = row["NombreTitular"]?.ToString(),
                    Nivel = row["Nivel"]?.ToString(),
                    Saldo = row["Saldo"] != DBNull.Value ? Convert.ToDecimal(row["Saldo"]) : null,
                    FechaVencimiento = row["FechaVencimiento"] != DBNull.Value ? Convert.ToDateTime(row["FechaVencimiento"]) : null,
                    Activa = row["Activa"] != DBNull.Value && Convert.ToBoolean(row["Activa"]),
                    Vencida = row["Vencida"] != DBNull.Value && Convert.ToInt32(row["Vencida"]) == 1,
                    DentroAhora = row["DentroAhora"] != DBNull.Value && Convert.ToInt32(row["DentroAhora"]) == 1
                };
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "Error al consultar saldo de {Codigo}", codigoTarjeta);
                return new SaldoTarjetaResponse { Exitoso = false, Mensaje = $"Error: {ex.Message}" };
            }
        }

        /// <summary>
        /// Ledger de movimientos (por tarjeta o global, con rango de fechas).
        /// </summary>
        public async Task<List<MovimientoTarjeta>> ListarMovimientosAsync(string? codigoTarjeta = null,
            DateTime? fechaInicio = null, DateTime? fechaFin = null, int top = 200)
        {
            var dt = await _db.ExecuteQueryAsync(
                "EXEC IOT_sp_ListarMovimientosTarjeta @CodigoTarjeta, @FechaInicio, @FechaFin, @Top",
                new SqlParameter[]
                {
                    new SqlParameter("@CodigoTarjeta", (object?)codigoTarjeta ?? DBNull.Value),
                    new SqlParameter("@FechaInicio", (object?)fechaInicio?.Date ?? DBNull.Value),
                    new SqlParameter("@FechaFin", (object?)fechaFin?.Date ?? DBNull.Value),
                    new SqlParameter("@Top", top)
                });

            var lista = new List<MovimientoTarjeta>();
            foreach (DataRow row in dt.Rows)
            {
                lista.Add(new MovimientoTarjeta
                {
                    Id = Convert.ToInt32(row["Id"]),
                    CodigoTarjeta = row["CodigoTarjeta"]?.ToString() ?? "",
                    NombreTitular = row["NombreTitular"]?.ToString(),
                    TipoMovimiento = row["TipoMovimiento"]?.ToString() ?? "",
                    Monto = Convert.ToDecimal(row["Monto"]),
                    MetodoPago = row["MetodoPago"] != DBNull.Value ? Convert.ToInt32(row["MetodoPago"]) : null,
                    MetodoPagoNombre = row["MetodoPagoNombre"]?.ToString(),
                    SaldoAnterior = Convert.ToDecimal(row["SaldoAnterior"]),
                    SaldoNuevo = Convert.ToDecimal(row["SaldoNuevo"]),
                    IdVehiculo = row["IdVehiculo"] != DBNull.Value ? Convert.ToInt32(row["IdVehiculo"]) : null,
                    PlacaTicket = row["PlacaTicket"]?.ToString(),
                    IdOperador = row["IdOperador"] != DBNull.Value ? Convert.ToInt32(row["IdOperador"]) : null,
                    NombreOperador = row["NombreOperador"]?.ToString(),
                    IdDispositivo = row["IdDispositivo"]?.ToString(),
                    Fecha = Convert.ToDateTime(row["Fecha"]),
                    Observacion = row["Observacion"]?.ToString()
                });
            }
            return lista;
        }

        // =============================================
        // ENTRADA POR BARRERA
        // =============================================

        /// <summary>
        /// Valida una tarjeta recargable para entrada (existe, activa,
        /// vigente, cuenta activa, no DENTRO). El saldo NO bloquea.
        /// </summary>
        public async Task<ValidarTarjetaRecargableResponse> ValidarTarjetaAsync(string codigoTarjeta)
        {
            try
            {
                var dt = await _db.ExecuteQueryAsync(
                    "EXEC IOT_sp_ValidarTarjetaRecargable @CodigoTarjeta",
                    new SqlParameter[] { new SqlParameter("@CodigoTarjeta", codigoTarjeta) });

                var row = dt.Rows[0];
                var exitoso = Convert.ToBoolean(row["Exitoso"]);

                return new ValidarTarjetaRecargableResponse
                {
                    Exitoso = exitoso,
                    MotivoRechazo = row["MotivoRechazo"]?.ToString(),
                    NombreTitular = row["NombreTitular"]?.ToString(),
                    NombreCuenta = row["NombreCuenta"]?.ToString(),
                    Nivel = row["Nivel"]?.ToString(),
                    Saldo = row["Saldo"] != DBNull.Value ? Convert.ToDecimal(row["Saldo"]) : null
                };
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "Error al validar tarjeta recargable {Codigo}", codigoTarjeta);
                return new ValidarTarjetaRecargableResponse { Exitoso = false, MotivoRechazo = "ERROR" };
            }
        }

        /// <summary>
        /// Registra la entrada de un ticket 'TR' (la tarjeta es la placa).
        /// El llamador debe haber validado la tarjeta antes.
        /// </summary>
        public async Task<RegistrarEntradaTarjetaResponse> RegistrarEntradaAsync(EntradaTarjetaRecargableRequest request)
        {
            try
            {
                var parameters = new SqlParameter[]
                {
                    new SqlParameter("@Placa",         request.CodigoTarjeta),
                    new SqlParameter("@Usuario",       request.Usuario),
                    new SqlParameter("@IdOperador",    request.IdOperador),
                    new SqlParameter("@IdDispositivo", request.IdDispositivo),
                    new SqlParameter("@strRateKey",    "TR")
                };

                var dt = await _db.ExecuteQueryAsync(
                    "EXEC IOT_sp_RegistrarEntrada @Placa, @Usuario, @IdOperador, @IdDispositivo, @strRateKey",
                    parameters);

                var row = dt.Rows[0];
                if (row["Id"] != DBNull.Value)
                {
                    _logger.LogInformation("✓ Entrada TR registrada - Tarjeta: {Codigo}, Id: {Id}",
                        request.CodigoTarjeta, row["Id"]);
                    return new RegistrarEntradaTarjetaResponse
                    {
                        Exitoso = true,
                        Mensaje = "Entrada registrada con tarjeta recargable",
                        Id = Convert.ToInt32(row["Id"]),
                        CodigoBarras = row["CodigoBarras"]?.ToString()
                    };
                }

                return new RegistrarEntradaTarjetaResponse
                {
                    Exitoso = false,
                    Mensaje = "No se pudo registrar la entrada"
                };
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "Error al registrar entrada TR {Codigo}", request.CodigoTarjeta);
                return new RegistrarEntradaTarjetaResponse { Exitoso = false, Mensaje = $"Error: {ex.Message}" };
            }
        }
    }
}
