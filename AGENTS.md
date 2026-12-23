# AGENTS.md — ParqueoIzalcoAPI (Datapark IOT)

Guía de arquitectura, convenciones y base de datos para este proyecto.
**Lee este archivo antes de implementar cualquier cambio.**

> **Regla principal:** NO modificar código existente (controllers, services,
> models, Program.cs, appsettings) ni objetos de BD existentes (tablas, SPs)
> sin autorización explícita del usuario. Las nuevas funcionalidades se agregan
> **siguiendo el patrón ya establecido**, sin tocar lo que funciona.

---

## 1. ¿Qué es este proyecto?

API REST de control de parqueo (sistema IOT "Datapark"). Integra dispositivos
físicos: barreras (Controllino), estaciones de entrada/salida (ENTRY/EXIT),
PayStations (PS) y puntos de venta (POS). Sirve además un portal web estático
desde `wwwroot/visitas/` (HTML + JS + CSS, sin framework de frontend).

- **Stack:** .NET 8, ASP.NET Core, `Microsoft.Data.SqlClient` 5.1.5 (ADO.NET
  puro, **NO** Entity Framework), Swashbuckle (Swagger).
- **Ejecutar:** `dotnet run` → `http://localhost:5225`, Swagger en `/swagger`,
  portal en `/visitas/index.html` (la raíz `/` redirige a `/visitas/login.html`).
- **Compilar:** `dotnet build`.

## 2. Arquitectura en capas

```
HTTP → Controller → IService (Service) → IDatabaseService → SQL Server
                                      ↘ Stored Procedures IOT_sp_* / SQL directo
```

| Capa | Ubicación | Responsabilidad |
|---|---|---|
| Controller | `Controllers/XxxController.cs` | Validar input, llamar servicio, envolver en `ApiResponse<T>`, elegir status code. **Sin SQL.** |
| Service + Interface | `Services/XxxService.cs` | Lógica de negocio/orquestación. La interfaz `IXxxService` vive **en el mismo archivo** que la clase. |
| DatabaseService | `Services/DatabaseService.cs` | Único punto de acceso a BD: `ExecuteQueryAsync` (DataTable), `ExecuteScalarAsync<T>`, `ExecuteNonQueryAsync`, `GetConnectionAsync`. |
| Models | `Models/XxxModels.cs` | POCOs: entidades, `XxxRequest`, `XxxResponse`. Agrupados por dominio. |

### Ejemplo del patrón (copiar esta forma)

```csharp
// En el SERVICE — siempre try/catch, respuesta {Exitoso, Mensaje}
public async Task<XxxResponse> HacerAlgoAsync(XxxRequest request)
{
    try
    {
        var parameters = new SqlParameter[]
        {
            new SqlParameter("@Param", request.Valor)
        };
        var dt = await _db.ExecuteQueryAsync(
            "EXEC IOT_sp_HacerAlgo @Param", parameters);

        if (dt.Rows.Count > 0)
        {
            var row = dt.Rows[0];
            return new XxxResponse
            {
                Exitoso = Convert.ToBoolean(row["Exitoso"]),
                Mensaje = row["Mensaje"]?.ToString() ?? ""
            };
        }
        return new XxxResponse { Exitoso = false, Mensaje = "Sin respuesta" };
    }
    catch (Exception ex)
    {
        _logger.LogError(ex, "Error al hacer algo");
        return new XxxResponse { Exitoso = false, Mensaje = $"Error: {ex.Message}" };
    }
}
```

```csharp
// En el CONTROLLER — ApiResponse<T> envolviendo el resultado del servicio
return Ok(new ApiResponse<XxxResponse>
{
    Exitoso = resultado.Exitoso,
    Mensaje = resultado.Mensaje,
    Data = resultado
});
```

## 3. Convenciones obligatorias

### Código C#
- Interfaces: `IXxxService` **en el mismo archivo** que `XxxService`.
- Toda respuesta de servicio: clase `XxxResponse` con `bool Exitoso` +
  `string Mensaje`. Los SPs también devuelven columnas `Exitoso`/`Mensaje`.
- Toda respuesta de controller: `ApiResponse<T>` (definida en
  `Models/BarreraModels.cs`) con `Exitoso`, `Mensaje`, `Data`, `Timestamp`.
- Parámetros SQL **siempre** con `SqlParameter` (nunca concatenar strings).
- Nulos de BD: `row["Col"] == DBNull.Value ? ... : Convert.ToXxx(row["Col"])`
  o `(object?)valor ?? DBNull.Value` al enviar parámetros.
- `ILogger<T>` inyectado por constructor en servicios y controllers.
  Los mensajes de log usan emojis: `✓` éxito, `⚠️` advertencia.
- Async/await en toda la cadena; métodos terminan en `...Async`.
- XML doc comments `/// <summary>` en endpoints y métodos públicos de servicio.
- Servicios se registran manualmente en `Program.cs`
  (`builder.Services.AddSingleton<IXxxService, XxxService>()`).
  **Excepción existente:** `AsistenciaService` es `AddScoped`.

### Endpoints
- Ruta base: `[Route("api/[controller]")]` → `api/pago`, `api/visitas`, etc.
- Verbos REST: `HttpGet` consultas, `HttpPost` crear/acciones,
  `HttpPut` actualizar, `HttpDelete` eliminar.
- Validación en el controller (`null`, `IsNullOrWhiteSpace`) → `BadRequest`.
- Resultado `Exitoso=false` del servicio → `BadRequest` o `NotFound`
  (seguir el contexto del endpoint).
- Errores inesperados → `StatusCode(500, ApiResponse<...>)`.

### Base de datos
- **Prefijo obligatorio:** tablas `IOT_Xxx`, stored procedures `IOT_sp_Xxx`.
- Naming de SPs: `IOT_sp_{Verbo}{Entidad}` — verbos en uso: `Listar`,
  `Crear`, `Actualizar`, `Eliminar`, `Registrar`, `Obtener`, `Consultar`,
  `Validar`, `Calcular`, `Buscar`, `Generar`, `Guardar`, `Marcar`,
  `Cerrar`, `Incrementar`, `Cambiar`, `Resetear`, `Ejecutar`.
- Los SPs devuelven resultset con columnas `Exitoso` (bit) y `Mensaje`
  (varchar), más datos propios.
- Acceso a BD: preferir **siempre** un SP. Solo hay un precedente de SQL
  directo (`INSERT` a `IOT_AperturaCierre` en `PagoService`); cualquier
  SQL inline adicional requiere autorización.
- **Los SPs y tablas viven en la BD, NO en el repo.** Los cambios de esquema
  se aplican directo en la BD local, pero **todo cambio de BD debe quedar
  también en un script** dentro de la carpeta `DB/` con nombre
  `YYYY-MM-DD_Modulo.sql` (etiquetado por fecha y descripción de cambios al
  inicio del archivo), idempotente (`IF NOT EXISTS`, `CREATE OR ALTER`),
  listo para copiar/pegar en la MiniPC servidor de producción.
- **ENCODING:** los `.sql` se guardan en UTF-8 **con BOM**. Por sqlcmd usar
  `sqlcmd -i archivo.sql -f 65001` — sin el flag ni BOM los acentos/ñ de los
  SPs quedan corruptos (`ó`→`Ã³`). En SSMS basta abrir y ejecutar.
  (Bug histórico: los SPs preexistentes ya tienen comentarios/mensajes
  corruptos `�`/`ǭ` desde antes; no tocarlos salvo pedido expreso.)

## 4. Base de datos local `Datapark`

- **Servidor:** `localhost,1433` · **BD:** `Datapark` · **Usuario:** `pos`
- Connection string en `appsettings.json` → `ConnectionStrings:DataparkConnection`.
- Consultar desde terminal:
  ```bash
  sqlcmd -S 'localhost,1433' -U pos -P 'Po$2025#' -d Datapark -C -N -Q "SELECT 1"
  ```

### Tablas principales (`IOT_*`)

| Tabla | Propósito |
|---|---|
| `IOT_Vehiculos` | Registro central de tickets. `Estado` ('DENTRO'/salida), `bitEntry`/`bitPaid`/`bitExit`/`bitCopy` (int flags), `strRateKey` (tarifa), `OperationType`, `FechaPago`, `Monto`, `CodigoBarras`. |
| `IOT_ControlDeSitio` | Config del sitio (1 fila activa): nombre, NIT/NRC, logo, `TotalEspacios`. Se cachea en memoria vía `SitioService`. |
| `IOT_Tarifas` | Tarifas por `strRateKey`: `L` General/Normal, `M` Moto, `P` Pesado, `Z` Cortesía, `T` Tarjeta acceso, `E` Ticket extraviado, `EP` Extraviado pesado, `TR` Tarjeta recargable (prepago). |
| `IOT_Dispositivos` | 8 dispositivos: `ENTRY_01/03`, `EXIT_02/04`, `PS_05/06` (PayStation), `POS_07/08`. Tipo `MIXTO`. |
| `IOT_Operadores` | Usuarios: uno por dispositivo (`TipoUsuario` OPERADOR/CAJA), más `admin` (ADMINISTRADOR) y `monitoreo` (MONITOREO). |
| `IOT_Barrera` | Estado/comando de barreras físicas (4 filas: una por ENTRY/EXIT). |
| `IOT_Tarjetas`, `IOT_Cuentas`, `IOT_NivelesAcceso`, `IOT_HorariosAcceso` | Control de acceso por tarjeta: tarjeta → cuenta → nivel de acceso → horarios. |
| `IOT_Visitantes`, `IOT_RegistroVisitas`, `IOT_TiposVisitante`, `IOT_AreasDestino` | Módulo de visitas (portal web). |
| `IOT_Logs`, `IOT_TiposLogs`, `IOT_ConfigAperturaManual`, `IOT_AperturaManual` | Bitácora de eventos IOT y aperturas manuales. |
| `IOT_AperturaCierre` | Cortes de caja (apertura/cierre por operador/dispositivo). |
| `IOT_ConfiguracionGracia`, `IOT_ConfiguracionTiemposGracia` | Tiempos de gracia por dispositivo (default 15 min post-pago). |
| `IOT_ConsecutivoTickets`, `IOT_OperationType` | Numeración de tickets por dispositivo/día; catálogo de tipos de operación. |
| `IOT_TiposDescuentos` | Catálogo de descuentos: `Codigo` (A10, B1…), `TipoDescuento` (PORCENTAJE/TIEMPO), `Valor` (% o minutos). `IOT_Vehiculos.Descuento` ('0' = sin descuento) guarda el código aplicado al ticket. |
| `IOT_TarjetasRecargables`, `IOT_NivelesTarjetaRecargable`, `IOT_MovimientosTarjeta` | Tarjetas prepago con saldo: titular+identificación+teléfono obligatorios, `FechaVencimiento` obligatoria, `IdCuenta` opcional, nivel NORMAL/VIP. `IOT_MovimientosTarjeta` es el ledger (RECARGA/DEBITO con `IdMetodoPago`, saldos, ticket, operador, dispositivo). |

### Stored procedures (`IOT_sp_*`)

~73 SPs. Los más usados por dominio:

- **Entrada/Salida:** `RegistrarEntradaAutomatica`, `RegistrarSalida`,
  `RegistrarEntrada`, `RegistrarEntradaApp`, `RegistrarSalidaSinCobro`,
  `RegistrarSalidaYReingresoPorGracia`, `GenerarCodigoBarras`,
  `CerrarTicketAntiguo`, `IncrementarBitCopy`.
- **Descuentos:** `ListarTiposDescuentos`, `CrearTipoDescuento`,
  `ActualizarTipoDescuento`, `AplicarDescuento`, `QuitarDescuento`.
  `IOT_sp_CalcularMonto` ya aplica el descuento del ticket internamente
  (TIEMPO resta minutos cobrables; PORCENTAJE rebaja el monto; redondeo
  hacia arriba a $0.05; E/EP no admiten).
- **Pago:** `CalcularMonto`, `RegistrarPagoDesdeApp`, `MarcarPagoSinCobro`,
  `ObtenerTiempoGracia`, `GuardarTiempoGracia`, `ListarConfiguracionesGracia`,
  `ObtenerModoCobro`, `CambiarModoCobro`, `GenerarReporteX`.
- **Barrera/Logs:** `ListarBarreras`, `ConsultarEstadoBarrera`,
  `CerrarBarreraManual`, `ResetearBarrera`, `RegistroLog`,
  `ConsultarLogs`, `MonitoreoLogs`, `ListarTiposLogs`,
  `RegistrarAperturaManual`, `EjecutarAperturaManualConLog`,
  `ObtenerEstadoApertura`, `ObtenerLogsParaApertura`,
  `AgregarLogAContexto`, `QuitarLogDeContexto`.
- **Visitas:** `ValidarOperador`, `ListarTiposVisitante`,
  `CrearTipoVisitante`, `ListarAreasDestino`, `CrearAreaDestino`,
  `BuscarVisitantes`, `CrearVisitante`, `ActualizarVisitante`,
  `RegistrarEntradaVisitante`, `RegistrarSalidaVisitante`,
  `ListarVisitasHoy`, `ListarVisitasDentro`, `BuscarVisitas`,
  `ActualizarObservacionVisita`, `ObtenerEstadisticasVisitas`.
- **Tarjetas/Cuentas:** `ListarTarjetas`, `CrearTarjeta`,
  `ActualizarTarjeta`, `EliminarTarjeta`, `ValidarTarjeta`,
  `ListarCuentas`, `CrearCuenta`, `ActualizarCuenta`, `EliminarCuenta`,
  `ListarNivelesAcceso`.
- **Tarjetas Recargables:** `ListarNivelesTarjeta`, `CrearTarjetaRecargable`,
  `ListarTarjetasRecargables`, `ObtenerTarjetaRecargable`,
  `ActualizarTarjetaRecargable`, `CambiarEstadoTarjetaRecargable`,
  `RecargarTarjeta`, `ConsultarSaldoTarjeta`, `ListarMovimientosTarjeta`,
  `ValidarTarjetaRecargable`, `PagarConTarjetaRecargable`.
  La entrada usa `RegistrarEntrada` con `strRateKey='TR'` (la tarjeta es la
  placa; `YA_DENTRO` rechaza siempre, sin excepción VIP). Saldo $0 **sí**
  puede entrar; `CalcularMonto` devuelve al final columnas extra
  `SaldoTarjeta/MontoDebitar/MontoEnCaja/FondosSuficientes/MensajeTarjeta` y
  `MontoCalculado` = porción que paga en caja. `RegistrarPagoDesdeApp`
  debita `MIN(saldo,total)` dentro de su transacción y fuerza
  `OperationType=4` ("Tarjeta Recargable") si hubo débito.
  `AplicarDescuento` rechaza tickets TR. Las RECARGAS entran efectivo a
  caja sin ser pago de ticket — `IOT_sp_GenerarReporteX` y
  `IOT_sp_RegistrarCierre` ya las devuelven como columnas extra al final
  (`CantidadRecargas`, `MontoRecargasEfectivo`, `MontoRecargasTarjeta`,
  `MontoRecargas`) filtradas por dispositivo y turno; `MontoTotal` sigue
  siendo solo tickets. Persistidas en `IOT_AperturaCierre.MontoRecargas`/
  `CantidadRecargas` (columnas nuevas, NULL en cortes viejos). La app las
  lee tolerante y las imprime como línea "Recargas Tarjeta" en el ticket
  de cierre/Reporte X.
- **Config/Varios:** `ObtenerConfigSitio`, `ActualizarConfigSitio`,
  `ListarDispositivos`, `RegistrarDispositivo`, `ObtenerDispositivo`,
  `ListarOperadores`, `CrearOperador`, `ListarTarifas`, `ActualizarTarifa`,
  `ObtenerEspaciosDisponibles`, `ConsultarConsecutivos`,
  `CrearTicketExtraviado`, `CrearTicketExtraviadoPesado`,
  `RegistrarApertura`, `RegistrarCierre`, `ListarTodosLosTiposLog`.
- **Permisos dinámicos (2026-12-22):** `IOT_Dispositivos` tiene
  `MacImpresora` + 7 flags `Permite*` (Entrada/Salida/Cobro/Recarga/
  Reimpresion/TicketPerdido/Cortes, default 1) y `IOT_PermisosApp` la
  matriz Acción×Rol (`PermiteOperador/Caja/Admin` — admin siempre 1).
  SPs: `ObtenerDispositivo` y `ListarDispositivos` devuelven esas
  columnas; `ObtenerPermisosApp`, `ActualizarConfigDispositivo` (params
  NULL = conservan; MAC '' = sin impresora) y `ActualizarPermisoApp`
  (no toca PermiteAdmin). `DispositivosController` expone
  `GET api/dispositivos`, `PUT api/dispositivos/{id}/config`,
  `GET api/dispositivos/permisos`, `PUT api/dispositivos/permisos/{accion}`;
  página admin `dispositivos.html`. La app Android los consume directo
  por JDBC (`PermisosManager`/`DispositivoManager`, permiso efectivo =
  rol ∩ dispositivo).
- **Config sitio + cortes (2026-12-22):** `ObtenerConfigSitio` y
  `ActualizarConfigSitio` incluyen `TotalEspacios` (param NULL conserva).
  ⚠️ `ActualizarConfigSitio` sobrescribe TODOS los demás campos — el
  request debe traer la fila completa (la página `configuracion.html`
  la carga primero). `IOT_sp_ListarCierres` nuevo: historial de
  `IOT_AperturaCierre` con filtros desde/hasta/dispositivo y flag
  `TurnoAbierto` (apertura sin cierre posterior). `CierresController`:
  `GET api/cierres`, `POST api/cierres/reporte-x` (el SP registra la
  fila REPORTE_X — es auditoría) y `POST api/cierres/cerrar` (sella el
  turno abierto — misma firma `{idOperador, nombreOperador,
  idDispositivo}`; el service llama `IOT_sp_RegistrarCierre`, mismo
  resultset que `GenerarReporteX` → reusa `ReporteXItem`). Páginas
  `configuracion.html` y `cortes.html` (admin-only); cortes muestra
  resumen consolidado del filtro (suma solo filas CIERRE — REPORTE_X
  duplicaría el periodo), modal de confirmación para el cierre y
  `@media print` que imprime solo el modal del resumen.

## 5. Checklist para agregar una funcionalidad nueva

1. **BD primero:** crear el SP `IOT_sp_Xxx` en la BD (con `Exitoso`/`Mensaje`
   en el resultset). Pedir autorización si requiere tabla/columna nueva.
2. **Modelos:** agregar `XxxRequest`/`XxxResponse` en el archivo
   `Models/{Dominio}Models.cs` del dominio correspondiente (crear el archivo
   solo si el dominio es nuevo).
3. **Servicio:** agregar método en `IXxxService` + `XxxService` siguiendo el
   patrón try/catch + `DataTable`. Si el dominio es nuevo: crear
   `Services/XxxService.cs` con interfaz en el mismo archivo y registrarlo
   en `Program.cs` como `AddSingleton`.
4. **Controller:** agregar endpoint en el controller existente del dominio
   (o crear `XxxController` si es dominio nuevo), envolviendo en
   `ApiResponse<T>`.
5. **Verificar:** `dotnet build` + probar en Swagger `/swagger`.

## 6. Qué NO hacer sin autorización

- Modificar SPs, tablas, columnas o datos existentes en `Datapark`.
- Cambiar `Program.cs`, `appsettings.json`, `DatabaseService` o el registro DI.
- Modificar servicios/controllers/models ya existentes (salvo la tarea pedida).
- Introducir EF Core, Dapper u otro ORM/acceso a datos distinto.
- Agregar archivos `.sql`, migraciones o carpetas nuevas a la raíz.
- Cambiar CORS, auth, `urls`, o el prefijo `IOT_`/`IOT_sp_`.

## 7. Notas y particularidades del código existente

- `Models/BarreraModels.cs` contiene `ApiResponse<T>` **y** los modelos de
  pago (histórico; `PagoModels.cs` no existe). Al agregar modelos de pago,
  seguirlos poniendo ahí hasta que se decida reorganizar.
- `IVehiculosService` está en su propio archivo `Services/IVehiculosService.cs`
  (excepción al patrón).
- `WeatherForecast.cs` / `WeatherForecastController.cs` son restos del
  template de .NET — no borrarlos sin autorización.
- El front-end en `wwwroot/visitas/` es JS vanilla que consume esta API
  (`site-config.js`, `visitas.js`, `tarifas.js`, etc.).
- **Portal:** `js/layout.js` es la ÚNICA fuente del menú lateral — las páginas
  secundarias declaran `<body data-page="ID">` y `<nav class="sidebar-nav">`
  vacío; `inicializarLayout()` hace auth + valida rol (`PAGINA_ROLES`) +
  inyecta el menú (`MENU_ITEMS`) + pinta el usuario. Para agregar una página:
  crear el HTML con ese patrón + 1 entrada en `MENU_ITEMS`/`PAGINA_ROLES`.
  `index.html` tiene su propio sidebar (sus primeros 5 items son secciones
  internas SPA con `navegarA()` + hash routing `#seccion`).
- **`js/ui.js`** — utilidades UI compartidas incluidas en todas las páginas
  internas: `mostrarToast()`/`toast()` con ícono por tipo (auto-crea
  `#toastContainer`), `filasSkeleton()`/`filaVacia()`/`htmlEstadoVacio()`
  (skeletons shimmer `.skel-bar`/`.skel-card` y empty states `.empty-state`),
  `animarNumero(el, valor, fmt)` (count-up — los KPIs del dashboard la usan;
  recuerda el último valor en `el.__valorActual`), `cerrarModal(id)`,
  `refrescarIconos()` (lucide tras innerHTML), y cierre global de
  `.modal-overlay` con ESC/click-fuera. NO duplicar estas funciones en las
  páginas.
- **Mini-sidebar:** en desktop `toggleSidebar()` aplica `.collapsed` al
  `.sidebar` = riel de 64px solo íconos con tooltip al hover (no oculta — el
  `transform:translateX` solo aplica ≤1024px). Preferencia en
  `localStorage('sidebar-mini')`, restaurada por ui.js al cargar.
  `#dashLastUpdate` lleva `.live-dot` (punto verde pulsante "en vivo").
- **`js/tema.js`** — corre síncrono en `<head>` y setea `data-theme` antes de
  pintar (sin flash). Prioridad: `localStorage('tema-ui')` >
  `IOT_ControlDeSitio.TemaUI` (BD, default `'CLARO'`) > claro. El toggle
  `.btn-tema` (un solo ícono sol/luna) alterna y persiste la preferencia.
  `:root` en `visitas.css` es la paleta CLARA; `[data-theme="oscuro"]` la
  oscura. Ambos declaran `color-scheme` (controles nativos: date-picker,
  scrollbars) — login.html lleva su propia copia de `.btn-tema`/vars porque
  no carga visitas.css.
- Los inputs de formulario llevan `autocomplete="off"` — sin él Chrome dibuja
  una flecha de autofill en campos que reconoce como contacto (teléfono,
  nombre, email).
- Recursos del portal servidos localmente en `wwwroot/visitas/vendor/`
  (lucide, chart.js) y `wwwroot/visitas/fonts/` (Inter woff2) — **sin CDNs**.
- Los `<script src>` y `<link href>` llevan `?v=` (versionado anti-caché —
  subir la fecha al cambiar archivos) y los estáticos se sirven con
  `Cache-Control: no-cache` (Program.cs).
- `IOT_Vehiculos.Estado` usa strings como `'DENTRO'`; los flags `bit*` son
  `int`, no `bit` en BD.
- Zona horaria: todo en `DateTime.Now`/`GETDATE()` (hora local del servidor).

---

- `IOT_Vehiculos.Descuento` (VARCHAR(10), default '0') guarda el código de
  `IOT_TiposDescuentos` aplicado; solo 1 descuento por ticket, sobrescribible
  mientras no esté pagado. Los tipos de log de descuentos son
  `DESCUENTO_APLICADO`, `DESCUENTO_REMOVIDO`, `DESCUENTO_CATALOGO`.
- Los SPs de descuento llaman internamente a `IOT_sp_RegistroLog` — sus
  parámetros `EXEC` no admiten expresiones, se arman en variables antes.

---

## 8. Ecosistema — la app Android NO usa esta API

El sistema tiene 3 consumidores que comparten **la misma BD `Datapark`**:

| Consumidor | Acceso a BD | Código |
|---|---|---|
| Dispositivos IOT + portal web | Esta API REST → SPs | `D:\proyectos\ParqueoIzalcoAPI` |
| **App Android operadores** | **JDBC jTDS directo → SPs** (sin API) | `D:\Parqueo_CEPA` (repo `cfburgos001/Parqueo_CEPA`, AGENTS.md propio) |
| PayStations/POS | Esta API → SPs | — |

**Consecuencias de diseño (obligatorias):**

1. **La lógica de negocio vive en los SPs** `IOT_sp_*` — es el contrato común.
   Si algo vive solo en un `Service` de esta API, la app Android nunca lo ve.
2. **Al agregar una funcionalidad aquí, preguntar al usuario si también va en
   la app** (si no lo indica). El usuario decide por feature; dar siempre
   recomendación. Ejemplo acordado: **descuentos SÍ van en la app, visibles
   solo para roles CAJA y ADMINISTRADOR**.
3. **Multi-sitio:** hay parqueos distintos — todo debe ser dinámico y
   configurable por BD (tablas `IOT_*` de config/catálogos), nunca valores
   hardcodeados ni supuestos de un solo sitio. La app lee su servidor de
   SharedPreferences (`ServerConfig`); los sitios comparten esquema pero no
   datos.
4. Compatibilidad con consumidores JDBC: los SPs deben devolver siempre las
   mismas columnas por nombre; columnas nuevas se agregan **al final** del
   resultset (la app lee por nombre, los clientes viejos las ignoran).
   Nunca renombrar, reordenar ni quitar columnas existentes.

### Referencia: sistemas comerciales (HUB JMS/DATAPARK/Jupiter)

El sistema se inspira en DATAPARK de HUB (de ahí el nombre de la BD).
Capacidades de referencia para evaluar roadmap: validaciones/descuentos
comerciales (ya implementado), suscripciones/abonados, LPR (reconocimiento
de placas), ticketless, pay-at-exit, monitoreo multi-carril en tiempo real,
reportes/BI (ocupación, ingresos), reservas, multi-sitio centralizado.

---

*Última actualización: 2026-12-17 — módulo Tarjetas Recargables (script `DB/2026-12-17_TarjetasRecargables.sql`, `TarjetasRecargablesController/Service/Models`, página `tarjetas-recargables.html`, `POST api/pago/tarjeta-recargable`). Menú unificado en `js/layout.js` (`MENU_ITEMS` + `PAGINA_ROLES`); archivos estáticos con `Cache-Control: no-cache` en `Program.cs`.*
