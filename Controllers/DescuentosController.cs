using ParqueoIzalcoAPI.Models;
using ParqueoIzalcoAPI.Services;
using Microsoft.AspNetCore.Mvc;

namespace ParqueoIzalcoAPI.Controllers
{
    [ApiController]
    [Route("api/[controller]")]
    public class DescuentosController : ControllerBase
    {
        private readonly IDescuentosService _descuentosService;
        private readonly ILogger<DescuentosController> _logger;

        public DescuentosController(IDescuentosService descuentosService, ILogger<DescuentosController> logger)
        {
            _descuentosService = descuentosService;
            _logger = logger;
        }

        /// <summary>
        /// Lista el catálogo de tipos de descuento
        /// </summary>
        /// <param name="soloActivos">Si es true, solo devuelve los activos (default)</param>
        [HttpGet]
        [ProducesResponseType(typeof(ApiResponse<List<TipoDescuento>>), 200)]
        public async Task<IActionResult> Listar([FromQuery] bool soloActivos = true)
        {
            try
            {
                var lista = await _descuentosService.ListarTiposDescuentosAsync(soloActivos);

                return Ok(new ApiResponse<List<TipoDescuento>>
                {
                    Exitoso = true,
                    Mensaje = $"{lista.Count} descuentos encontrados",
                    Data = lista
                });
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "Error al listar tipos de descuento");
                return StatusCode(500, new ApiResponse<List<TipoDescuento>>
                {
                    Exitoso = false,
                    Mensaje = $"Error: {ex.Message}"
                });
            }
        }

        /// <summary>
        /// Crea un nuevo tipo de descuento en el catálogo
        /// </summary>
        [HttpPost]
        [ProducesResponseType(typeof(ApiResponse<DescuentoResponse>), 200)]
        public async Task<IActionResult> Crear([FromBody] CrearTipoDescuentoRequest request)
        {
            try
            {
                if (request == null || string.IsNullOrWhiteSpace(request.Codigo))
                {
                    return BadRequest(new ApiResponse<DescuentoResponse>
                    {
                        Exitoso = false,
                        Mensaje = "El código del descuento es requerido"
                    });
                }

                _logger.LogInformation("Creando descuento - Código: {Codigo}, Tipo: {Tipo}, Valor: {Valor}",
                    request.Codigo, request.TipoDescuento, request.Valor);

                var resultado = await _descuentosService.CrearTipoDescuentoAsync(request);

                if (!resultado.Exitoso)
                {
                    return BadRequest(new ApiResponse<DescuentoResponse>
                    {
                        Exitoso = false,
                        Mensaje = resultado.Mensaje,
                        Data = resultado
                    });
                }

                return Ok(new ApiResponse<DescuentoResponse>
                {
                    Exitoso = true,
                    Mensaje = resultado.Mensaje,
                    Data = resultado
                });
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "Error al crear tipo de descuento");
                return StatusCode(500, new ApiResponse<DescuentoResponse>
                {
                    Exitoso = false,
                    Mensaje = $"Error: {ex.Message}"
                });
            }
        }

        /// <summary>
        /// Actualiza un tipo de descuento del catálogo
        /// </summary>
        [HttpPut("{id}")]
        [ProducesResponseType(typeof(ApiResponse<DescuentoResponse>), 200)]
        public async Task<IActionResult> Actualizar(int id, [FromBody] ActualizarTipoDescuentoRequest request)
        {
            try
            {
                if (request == null || string.IsNullOrWhiteSpace(request.Codigo))
                {
                    return BadRequest(new ApiResponse<DescuentoResponse>
                    {
                        Exitoso = false,
                        Mensaje = "El código del descuento es requerido"
                    });
                }

                request.Id = id;
                var resultado = await _descuentosService.ActualizarTipoDescuentoAsync(request);

                if (!resultado.Exitoso)
                {
                    return BadRequest(new ApiResponse<DescuentoResponse>
                    {
                        Exitoso = false,
                        Mensaje = resultado.Mensaje,
                        Data = resultado
                    });
                }

                return Ok(new ApiResponse<DescuentoResponse>
                {
                    Exitoso = true,
                    Mensaje = resultado.Mensaje,
                    Data = resultado
                });
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "Error al actualizar tipo de descuento - Id: {Id}", id);
                return StatusCode(500, new ApiResponse<DescuentoResponse>
                {
                    Exitoso = false,
                    Mensaje = $"Error: {ex.Message}"
                });
            }
        }

        /// <summary>
        /// Aplica un descuento a un ticket por placa (ticket DENTRO y sin pago)
        /// </summary>
        [HttpPost("aplicar")]
        [ProducesResponseType(typeof(ApiResponse<AplicarDescuentoResponse>), 200)]
        public async Task<IActionResult> Aplicar([FromBody] AplicarDescuentoRequest request)
        {
            try
            {
                if (request == null || string.IsNullOrWhiteSpace(request.Placa) || string.IsNullOrWhiteSpace(request.CodigoDescuento))
                {
                    return BadRequest(new ApiResponse<AplicarDescuentoResponse>
                    {
                        Exitoso = false,
                        Mensaje = "La placa y el código de descuento son requeridos"
                    });
                }

                _logger.LogInformation("Aplicando descuento - Placa: {Placa}, Código: {Codigo}",
                    request.Placa, request.CodigoDescuento);

                var resultado = await _descuentosService.AplicarDescuentoAsync(request);

                if (!resultado.Exitoso)
                {
                    return BadRequest(new ApiResponse<AplicarDescuentoResponse>
                    {
                        Exitoso = false,
                        Mensaje = resultado.Mensaje,
                        Data = resultado
                    });
                }

                return Ok(new ApiResponse<AplicarDescuentoResponse>
                {
                    Exitoso = true,
                    Mensaje = resultado.Mensaje,
                    Data = resultado
                });
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "Error al aplicar descuento");
                return StatusCode(500, new ApiResponse<AplicarDescuentoResponse>
                {
                    Exitoso = false,
                    Mensaje = $"Error: {ex.Message}"
                });
            }
        }

        /// <summary>
        /// Quita el descuento aplicado a un ticket por placa
        /// </summary>
        [HttpPost("quitar")]
        [ProducesResponseType(typeof(ApiResponse<QuitarDescuentoResponse>), 200)]
        public async Task<IActionResult> Quitar([FromBody] QuitarDescuentoRequest request)
        {
            try
            {
                if (request == null || string.IsNullOrWhiteSpace(request.Placa))
                {
                    return BadRequest(new ApiResponse<QuitarDescuentoResponse>
                    {
                        Exitoso = false,
                        Mensaje = "La placa es requerida"
                    });
                }

                var resultado = await _descuentosService.QuitarDescuentoAsync(request);

                if (!resultado.Exitoso)
                {
                    return BadRequest(new ApiResponse<QuitarDescuentoResponse>
                    {
                        Exitoso = false,
                        Mensaje = resultado.Mensaje,
                        Data = resultado
                    });
                }

                return Ok(new ApiResponse<QuitarDescuentoResponse>
                {
                    Exitoso = true,
                    Mensaje = resultado.Mensaje,
                    Data = resultado
                });
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "Error al quitar descuento");
                return StatusCode(500, new ApiResponse<QuitarDescuentoResponse>
                {
                    Exitoso = false,
                    Mensaje = $"Error: {ex.Message}"
                });
            }
        }
    }
}
