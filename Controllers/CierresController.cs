using ParqueoIzalcoAPI.Models;
using ParqueoIzalcoAPI.Services;
using Microsoft.AspNetCore.Mvc;

namespace ParqueoIzalcoAPI.Controllers
{
    [ApiController]
    [Route("api/[controller]")]
    public class CierresController : ControllerBase
    {
        private readonly ICierresService _cierresService;
        private readonly ILogger<CierresController> _logger;

        public CierresController(ICierresService cierresService, ILogger<CierresController> logger)
        {
            _cierresService = cierresService;
            _logger = logger;
        }

        /// <summary>
        /// Historial de aperturas, cierres y reportes X.
        /// Filtros opcionales: desde/hasta (yyyy-MM-dd) y dispositivo.
        /// </summary>
        [HttpGet]
        [ProducesResponseType(typeof(ApiResponse<List<CierreItem>>), 200)]
        public async Task<IActionResult> Listar(
            [FromQuery] DateTime? desde,
            [FromQuery] DateTime? hasta,
            [FromQuery] string? dispositivo)
        {
            try
            {
                var lista = await _cierresService.ListarCierresAsync(desde, hasta, dispositivo);

                return Ok(new ApiResponse<List<CierreItem>>
                {
                    Exitoso = true,
                    Mensaje = $"{lista.Count} registros encontrados",
                    Data = lista
                });
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "Error al listar cierres");
                return StatusCode(500, new ApiResponse<List<CierreItem>>
                {
                    Exitoso = false,
                    Mensaje = $"Error: {ex.Message}"
                });
            }
        }

        /// <summary>
        /// Reporte X del turno abierto de un dispositivo (queda registrado
        /// como REPORTE_X en el historial).
        /// </summary>
        [HttpPost("reporte-x")]
        [ProducesResponseType(typeof(ApiResponse<ReporteXItem>), 200)]
        public async Task<IActionResult> GenerarReporteX([FromBody] ReporteXRequest request)
        {
            try
            {
                if (request == null || string.IsNullOrWhiteSpace(request.IdDispositivo))
                {
                    return BadRequest(new ApiResponse<ReporteXItem>
                    {
                        Exitoso = false,
                        Mensaje = "El dispositivo es requerido"
                    });
                }

                _logger.LogInformation("Generando reporte X - Dispositivo: {Dispositivo}, Operador: {Operador}",
                    request.IdDispositivo, request.NombreOperador);

                var resultado = await _cierresService.GenerarReporteXAsync(
                    request.IdOperador, request.NombreOperador ?? "Portal", request.IdDispositivo);

                if (!resultado.Exitoso)
                {
                    return BadRequest(new ApiResponse<ReporteXItem>
                    {
                        Exitoso = false,
                        Mensaje = resultado.Mensaje,
                        Data = resultado
                    });
                }

                return Ok(new ApiResponse<ReporteXItem>
                {
                    Exitoso = true,
                    Mensaje = resultado.Mensaje,
                    Data = resultado
                });
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "Error al generar reporte X");
                return StatusCode(500, new ApiResponse<ReporteXItem>
                {
                    Exitoso = false,
                    Mensaje = $"Error: {ex.Message}"
                });
            }
        }

        /// <summary>
        /// Registra el CIERRE del turno abierto de un dispositivo.
        /// Operación que sella la caja — el frontend pide confirmación.
        /// </summary>
        [HttpPost("cerrar")]
        [ProducesResponseType(typeof(ApiResponse<ReporteXItem>), 200)]
        public async Task<IActionResult> RegistrarCierre([FromBody] ReporteXRequest request)
        {
            try
            {
                if (request == null || string.IsNullOrWhiteSpace(request.IdDispositivo))
                {
                    return BadRequest(new ApiResponse<ReporteXItem>
                    {
                        Exitoso = false,
                        Mensaje = "El dispositivo es requerido"
                    });
                }

                _logger.LogInformation("Registrando CIERRE - Dispositivo: {Dispositivo}, Operador: {Operador}",
                    request.IdDispositivo, request.NombreOperador);

                var resultado = await _cierresService.RegistrarCierreAsync(
                    request.IdOperador, request.NombreOperador ?? "Portal", request.IdDispositivo);

                if (!resultado.Exitoso)
                {
                    return BadRequest(new ApiResponse<ReporteXItem>
                    {
                        Exitoso = false,
                        Mensaje = resultado.Mensaje,
                        Data = resultado
                    });
                }

                return Ok(new ApiResponse<ReporteXItem>
                {
                    Exitoso = true,
                    Mensaje = resultado.Mensaje,
                    Data = resultado
                });
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "Error al registrar cierre");
                return StatusCode(500, new ApiResponse<ReporteXItem>
                {
                    Exitoso = false,
                    Mensaje = $"Error: {ex.Message}"
                });
            }
        }
    }
}
