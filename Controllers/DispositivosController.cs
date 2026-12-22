using ParqueoIzalcoAPI.Models;
using ParqueoIzalcoAPI.Services;
using Microsoft.AspNetCore.Mvc;

namespace ParqueoIzalcoAPI.Controllers
{
    [ApiController]
    [Route("api/[controller]")]
    public class DispositivosController : ControllerBase
    {
        private readonly IDispositivosService _dispositivosService;
        private readonly ILogger<DispositivosController> _logger;

        public DispositivosController(IDispositivosService dispositivosService, ILogger<DispositivosController> logger)
        {
            _dispositivosService = dispositivosService;
            _logger = logger;
        }

        /// <summary>
        /// Lista los dispositivos del sitio con capacidades y MAC de impresora
        /// </summary>
        [HttpGet]
        [ProducesResponseType(typeof(ApiResponse<List<DispositivoItem>>), 200)]
        public async Task<IActionResult> Listar()
        {
            try
            {
                var lista = await _dispositivosService.ListarDispositivosAsync();

                return Ok(new ApiResponse<List<DispositivoItem>>
                {
                    Exitoso = true,
                    Mensaje = $"{lista.Count} dispositivos encontrados",
                    Data = lista
                });
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "Error al listar dispositivos");
                return StatusCode(500, new ApiResponse<List<DispositivoItem>>
                {
                    Exitoso = false,
                    Mensaje = $"Error: {ex.Message}"
                });
            }
        }

        /// <summary>
        /// Actualiza la MAC de impresora y capacidades de un dispositivo.
        /// Los campos null conservan su valor actual.
        /// </summary>
        [HttpPut("{id}/config")]
        [ProducesResponseType(typeof(ApiResponse<DispositivoResponse>), 200)]
        public async Task<IActionResult> ActualizarConfig(string id, [FromBody] ActualizarConfigDispositivoRequest request)
        {
            try
            {
                if (request == null)
                {
                    return BadRequest(new ApiResponse<DispositivoResponse>
                    {
                        Exitoso = false,
                        Mensaje = "El cuerpo de la petición es requerido"
                    });
                }

                request.IdDispositivo = id;
                _logger.LogInformation("Actualizando config de dispositivo - {Id}", id);

                var resultado = await _dispositivosService.ActualizarConfigDispositivoAsync(request);

                if (!resultado.Exitoso)
                {
                    return BadRequest(new ApiResponse<DispositivoResponse>
                    {
                        Exitoso = false,
                        Mensaje = resultado.Mensaje,
                        Data = resultado
                    });
                }

                return Ok(new ApiResponse<DispositivoResponse>
                {
                    Exitoso = true,
                    Mensaje = resultado.Mensaje,
                    Data = resultado
                });
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "Error al actualizar config del dispositivo - {Id}", id);
                return StatusCode(500, new ApiResponse<DispositivoResponse>
                {
                    Exitoso = false,
                    Mensaje = $"Error: {ex.Message}"
                });
            }
        }

        /// <summary>
        /// Matriz de permisos por rol de la app Android
        /// </summary>
        [HttpGet("permisos")]
        [ProducesResponseType(typeof(ApiResponse<List<PermisoAppItem>>), 200)]
        public async Task<IActionResult> ListarPermisos()
        {
            try
            {
                var lista = await _dispositivosService.ListarPermisosAppAsync();

                return Ok(new ApiResponse<List<PermisoAppItem>>
                {
                    Exitoso = true,
                    Mensaje = $"{lista.Count} permisos encontrados",
                    Data = lista
                });
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "Error al listar permisos de la app");
                return StatusCode(500, new ApiResponse<List<PermisoAppItem>>
                {
                    Exitoso = false,
                    Mensaje = $"Error: {ex.Message}"
                });
            }
        }

        /// <summary>
        /// Actualiza un permiso de la matriz por rol (admin siempre habilitado)
        /// </summary>
        [HttpPut("permisos/{accion}")]
        [ProducesResponseType(typeof(ApiResponse<DispositivoResponse>), 200)]
        public async Task<IActionResult> ActualizarPermiso(string accion, [FromBody] ActualizarPermisoAppRequest request)
        {
            try
            {
                if (request == null)
                {
                    return BadRequest(new ApiResponse<DispositivoResponse>
                    {
                        Exitoso = false,
                        Mensaje = "El cuerpo de la petición es requerido"
                    });
                }

                request.Accion = accion;
                _logger.LogInformation("Actualizando permiso de app - {Accion}", accion);

                var resultado = await _dispositivosService.ActualizarPermisoAppAsync(request);

                if (!resultado.Exitoso)
                {
                    return BadRequest(new ApiResponse<DispositivoResponse>
                    {
                        Exitoso = false,
                        Mensaje = resultado.Mensaje,
                        Data = resultado
                    });
                }

                return Ok(new ApiResponse<DispositivoResponse>
                {
                    Exitoso = true,
                    Mensaje = resultado.Mensaje,
                    Data = resultado
                });
            }
            catch (Exception ex)
            {
                _logger.LogError(ex, "Error al actualizar permiso - {Accion}", accion);
                return StatusCode(500, new ApiResponse<DispositivoResponse>
                {
                    Exitoso = false,
                    Mensaje = $"Error: {ex.Message}"
                });
            }
        }
    }
}
