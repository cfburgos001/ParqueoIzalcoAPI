using Microsoft.AspNetCore.Mvc;
using ParqueoIzalcoAPI.Models;
using ParqueoIzalcoAPI.Services;

namespace ParqueoIzalcoAPI.Controllers
{
    [ApiController]
    [Route("api/[controller]")]
    public class TarjetasRecargablesController : ControllerBase
    {
        private readonly ITarjetasRecargablesService _service;
        private readonly ILogger<TarjetasRecargablesController> _logger;

        public TarjetasRecargablesController(ITarjetasRecargablesService service,
            ILogger<TarjetasRecargablesController> logger)
        {
            _service = service;
            _logger = logger;
        }

        /// <summary>
        /// Lista los niveles de tarjeta recargable (NORMAL, VIP…)
        /// </summary>
        [HttpGet("niveles")]
        public async Task<IActionResult> ListarNiveles()
        {
            try
            {
                var niveles = await _service.ListarNivelesAsync();
                return Ok(new ApiResponse<List<NivelTarjetaRecargable>>
                {
                    Exitoso = true,
                    Mensaje = $"{niveles.Count} niveles encontrados",
                    Data = niveles
                });
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "Error al listar niveles de tarjeta");
                return StatusCode(500, new ApiResponse<object> { Exitoso = false, Mensaje = $"Error: {ex.Message}" });
            }
        }

        /// <summary>
        /// Lista las tarjetas recargables con saldo, nivel y cuenta.
        /// </summary>
        [HttpGet]
        public async Task<IActionResult> ListarTarjetas(
            [FromQuery] bool soloActivas = false, [FromQuery] string? busqueda = null)
        {
            try
            {
                var tarjetas = await _service.ListarTarjetasAsync(soloActivas, busqueda);
                return Ok(new ApiResponse<List<TarjetaRecargable>>
                {
                    Exitoso = true,
                    Mensaje = $"{tarjetas.Count} tarjetas encontradas",
                    Data = tarjetas
                });
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "Error al listar tarjetas recargables");
                return StatusCode(500, new ApiResponse<object> { Exitoso = false, Mensaje = $"Error: {ex.Message}" });
            }
        }

        /// <summary>
        /// Detalle de una tarjeta por su código.
        /// </summary>
        [HttpGet("{codigoTarjeta}")]
        public async Task<IActionResult> ObtenerTarjeta(string codigoTarjeta)
        {
            if (string.IsNullOrWhiteSpace(codigoTarjeta))
                return BadRequest(new ApiResponse<object> { Exitoso = false, Mensaje = "El código es requerido" });

            try
            {
                var tarjeta = await _service.ObtenerTarjetaAsync(codigoTarjeta);
                if (tarjeta == null)
                    return NotFound(new ApiResponse<object> { Exitoso = false, Mensaje = "La tarjeta no existe" });

                return Ok(new ApiResponse<TarjetaRecargable>
                {
                    Exitoso = true,
                    Mensaje = "Tarjeta encontrada",
                    Data = tarjeta
                });
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "Error al obtener tarjeta {Codigo}", codigoTarjeta);
                return StatusCode(500, new ApiResponse<object> { Exitoso = false, Mensaje = $"Error: {ex.Message}" });
            }
        }

        /// <summary>
        /// Crea una tarjeta recargable (con saldo inicial opcional).
        /// </summary>
        [HttpPost]
        public async Task<IActionResult> CrearTarjeta([FromBody] CrearTarjetaRecargableRequest request)
        {
            if (request == null || string.IsNullOrWhiteSpace(request.CodigoTarjeta))
                return BadRequest(new ApiResponse<object> { Exitoso = false, Mensaje = "El código de tarjeta es requerido" });

            try
            {
                var resultado = await _service.CrearTarjetaAsync(request);
                return resultado.Exitoso
                    ? Ok(new ApiResponse<TarjetaRecargableResponse> { Exitoso = true, Mensaje = resultado.Mensaje, Data = resultado })
                    : BadRequest(new ApiResponse<TarjetaRecargableResponse> { Exitoso = false, Mensaje = resultado.Mensaje, Data = resultado });
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "Error al crear tarjeta recargable");
                return StatusCode(500, new ApiResponse<object> { Exitoso = false, Mensaje = $"Error: {ex.Message}" });
            }
        }

        /// <summary>
        /// Actualiza datos de la tarjeta (nunca el saldo).
        /// </summary>
        [HttpPut("{id}")]
        public async Task<IActionResult> ActualizarTarjeta(int id, [FromBody] ActualizarTarjetaRecargableRequest request)
        {
            if (request == null) request = new ActualizarTarjetaRecargableRequest();
            request.Id = id;

            try
            {
                var resultado = await _service.ActualizarTarjetaAsync(request);
                return resultado.Exitoso
                    ? Ok(new ApiResponse<TarjetaRecargableResponse> { Exitoso = true, Mensaje = resultado.Mensaje, Data = resultado })
                    : BadRequest(new ApiResponse<TarjetaRecargableResponse> { Exitoso = false, Mensaje = resultado.Mensaje, Data = resultado });
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "Error al actualizar tarjeta #{Id}", id);
                return StatusCode(500, new ApiResponse<object> { Exitoso = false, Mensaje = $"Error: {ex.Message}" });
            }
        }

        /// <summary>
        /// Activa o desactiva una tarjeta.
        /// </summary>
        [HttpPost("{id}/estado")]
        public async Task<IActionResult> CambiarEstado(int id, [FromBody] CambiarEstadoTarjetaRequest request)
        {
            try
            {
                var resultado = await _service.CambiarEstadoAsync(id, request?.Activa ?? true);
                return resultado.Exitoso
                    ? Ok(new ApiResponse<TarjetaRecargableResponse> { Exitoso = true, Mensaje = resultado.Mensaje, Data = resultado })
                    : BadRequest(new ApiResponse<TarjetaRecargableResponse> { Exitoso = false, Mensaje = resultado.Mensaje, Data = resultado });
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "Error al cambiar estado de tarjeta #{Id}", id);
                return StatusCode(500, new ApiResponse<object> { Exitoso = false, Mensaje = $"Error: {ex.Message}" });
            }
        }

        /// <summary>
        /// Recarga saldo (método 1=efectivo, 2=tarjeta). Queda en el ledger
        /// para el corte de caja y en los logs de monitoreo.
        /// </summary>
        [HttpPost("recargar")]
        public async Task<IActionResult> Recargar([FromBody] RecargarTarjetaRequest request)
        {
            if (request == null || string.IsNullOrWhiteSpace(request.CodigoTarjeta))
                return BadRequest(new ApiResponse<object> { Exitoso = false, Mensaje = "El código de tarjeta es requerido" });
            if (request.Monto <= 0)
                return BadRequest(new ApiResponse<object> { Exitoso = false, Mensaje = "El monto debe ser mayor a $0.00" });

            try
            {
                var resultado = await _service.RecargarAsync(request);
                return resultado.Exitoso
                    ? Ok(new ApiResponse<RecargarTarjetaResponse> { Exitoso = true, Mensaje = resultado.Mensaje, Data = resultado })
                    : BadRequest(new ApiResponse<RecargarTarjetaResponse> { Exitoso = false, Mensaje = resultado.Mensaje, Data = resultado });
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "Error al recargar tarjeta {Codigo}", request.CodigoTarjeta);
                return StatusCode(500, new ApiResponse<object> { Exitoso = false, Mensaje = $"Error: {ex.Message}" });
            }
        }

        /// <summary>
        /// Consulta el saldo disponible de una tarjeta (estaciones de pago).
        /// </summary>
        [HttpGet("saldo/{codigoTarjeta}")]
        public async Task<IActionResult> ConsultarSaldo(string codigoTarjeta)
        {
            if (string.IsNullOrWhiteSpace(codigoTarjeta))
                return BadRequest(new ApiResponse<object> { Exitoso = false, Mensaje = "El código es requerido" });

            try
            {
                var resultado = await _service.ConsultarSaldoAsync(codigoTarjeta);
                return resultado.Exitoso
                    ? Ok(new ApiResponse<SaldoTarjetaResponse> { Exitoso = true, Mensaje = resultado.Mensaje, Data = resultado })
                    : NotFound(new ApiResponse<SaldoTarjetaResponse> { Exitoso = false, Mensaje = resultado.Mensaje, Data = resultado });
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "Error al consultar saldo de {Codigo}", codigoTarjeta);
                return StatusCode(500, new ApiResponse<object> { Exitoso = false, Mensaje = $"Error: {ex.Message}" });
            }
        }

        /// <summary>
        /// Ledger de movimientos de saldo (por tarjeta o global, con fechas).
        /// </summary>
        [HttpGet("movimientos")]
        public async Task<IActionResult> ListarMovimientos(
            [FromQuery] string? codigoTarjeta = null,
            [FromQuery] DateTime? fechaInicio = null,
            [FromQuery] DateTime? fechaFin = null,
            [FromQuery] int top = 200)
        {
            try
            {
                var movs = await _service.ListarMovimientosAsync(codigoTarjeta, fechaInicio, fechaFin, top);
                return Ok(new ApiResponse<List<MovimientoTarjeta>>
                {
                    Exitoso = true,
                    Mensaje = $"{movs.Count} movimientos encontrados",
                    Data = movs
                });
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "Error al listar movimientos de tarjeta");
                return StatusCode(500, new ApiResponse<object> { Exitoso = false, Mensaje = $"Error: {ex.Message}" });
            }
        }

        /// <summary>
        /// Valida una tarjeta recargable para entrada (barrera).
        /// El saldo NO bloquea — puede ser 0.
        /// </summary>
        [HttpGet("validar/{codigoTarjeta}")]
        public async Task<IActionResult> ValidarTarjeta(string codigoTarjeta)
        {
            if (string.IsNullOrWhiteSpace(codigoTarjeta))
                return BadRequest(new ApiResponse<object> { Exitoso = false, Mensaje = "El código es requerido" });

            try
            {
                var resultado = await _service.ValidarTarjetaAsync(codigoTarjeta);
                return Ok(new ApiResponse<ValidarTarjetaRecargableResponse>
                {
                    Exitoso = resultado.Exitoso,
                    Mensaje = resultado.Exitoso ? "Tarjeta válida" : $"Rechazada: {resultado.MotivoRechazo}",
                    Data = resultado
                });
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "Error al validar tarjeta recargable {Codigo}", codigoTarjeta);
                return StatusCode(500, new ApiResponse<object> { Exitoso = false, Mensaje = $"Error: {ex.Message}" });
            }
        }

        /// <summary>
        /// Registra la entrada de un ticket 'TR' (la tarjeta es la placa).
        /// El dispositivo debe validar la tarjeta antes.
        /// </summary>
        [HttpPost("entrada")]
        public async Task<IActionResult> RegistrarEntrada([FromBody] EntradaTarjetaRecargableRequest request)
        {
            if (request == null || string.IsNullOrWhiteSpace(request.CodigoTarjeta))
                return BadRequest(new ApiResponse<object> { Exitoso = false, Mensaje = "El código de tarjeta es requerido" });

            try
            {
                var resultado = await _service.RegistrarEntradaAsync(request);
                return resultado.Exitoso
                    ? Ok(new ApiResponse<RegistrarEntradaTarjetaResponse> { Exitoso = true, Mensaje = resultado.Mensaje, Data = resultado })
                    : BadRequest(new ApiResponse<RegistrarEntradaTarjetaResponse> { Exitoso = false, Mensaje = resultado.Mensaje, Data = resultado });
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "Error al registrar entrada TR {Codigo}", request.CodigoTarjeta);
                return StatusCode(500, new ApiResponse<object> { Exitoso = false, Mensaje = $"Error: {ex.Message}" });
            }
        }
    }
}
