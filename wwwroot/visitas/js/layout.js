// =============================================
// LAYOUT COMPARTIDO — sidebar, auth y permisos
// Única fuente de verdad del menú para todas las
// páginas del portal. Incluir con:
//   <script src="/visitas/js/layout.js?v=X"></script>
//   <body data-page="tarjetas">   (id de página activa)
// =============================================

// Menú canónico — mismo orden/clases/iconos en todas las páginas.
// - seccion: deep-link de index.html (#inicio, #bitacora…)
// - pagina: archivo propio
// - clase: admin-only | caja-admin | monitoreo-admin (permiso por CSS)
const MENU_ITEMS = [
    { id: 'inicio',         texto: 'Inicio',              icono: 'layout-dashboard',   clase: '',                 href: '/visitas/index.html#inicio' },
    { id: 'bitacora',       texto: 'Bitácora de Accesos', icono: 'clipboard-list',     clase: '',                 href: '/visitas/index.html#bitacora' },
    { id: 'cerrar-tickets', texto: 'Cerrar Tickets',      icono: 'ticket',             clase: 'admin-only',       href: '/visitas/index.html#cerrar-tickets' },
    { id: 'tarifas',        texto: 'Tarifas',             icono: 'circle-dollar-sign', clase: 'admin-only',       href: '/visitas/index.html#tarifas' },
    { id: 'reportes-venta', texto: 'Reportes de Venta',   icono: 'bar-chart-3',        clase: 'caja-admin',       href: '/visitas/index.html#reportes-venta' },
    { id: 'tarjetas',       texto: 'Tarjetas de Acceso',  icono: 'credit-card',        clase: 'admin-only',       href: '/visitas/tarjetas.html' },
    { id: 'tarjetas-recargables', texto: 'Tarjetas Prepago', icono: 'wallet',          clase: 'admin-only',       href: '/visitas/tarjetas-recargables.html' },
    { id: 'descuentos',     texto: 'Descuentos',          icono: 'badge-percent',      clase: 'admin-only',       href: '/visitas/descuentos.html' },
    { id: 'dispositivos',   texto: 'Dispositivos',        icono: 'tablet-smartphone',  clase: 'admin-only',       href: '/visitas/dispositivos.html' },
    { id: 'cortes',         texto: 'Cortes de Caja',      icono: 'calculator',         clase: 'admin-only',       href: '/visitas/cortes.html' },
    { id: 'configuracion',  texto: 'Configuración',       icono: 'settings',           clase: 'admin-only',       href: '/visitas/configuracion.html' },
    { id: 'monitoreo',      texto: 'Monitoreo',           icono: 'activity',           clase: 'monitoreo-admin',  href: '/visitas/monitoreo.html' },
    { id: 'asistencia',     texto: 'Asistencia',          icono: 'bell-ring',          clase: 'caja-admin',       href: '/visitas/asistencia.html' }
];

// Roles permitidos por página (si no está, cualquier rol logueado entra)
const PAGINA_ROLES = {
    'tarjetas':   ['ADMINISTRADOR'],
    'tarjetas-recargables': ['ADMINISTRADOR'],
    'descuentos': ['ADMINISTRADOR'],
    'dispositivos': ['ADMINISTRADOR'],
    'cortes':       ['ADMINISTRADOR'],
    'configuracion':['ADMINISTRADOR'],
    'monitoreo':  ['ADMINISTRADOR', 'MONITOREO'],
    'asistencia': ['ADMINISTRADOR', 'CAJA']
};

/**
 * Verifica sesión, valida rol de la página, pinta sidebar y usuario.
 * Devuelve el operador o null si redirigió.
 * Requiere en el HTML:
 *   <body data-page="ID">  (opcional — marca el ítem activo del menú)
 *   .sidebar-nav           (contenedor donde inyecta el menú)
 *   #sidebarUserName / #sidebarUserRole
 */
function inicializarLayout() {
    const datos = sessionStorage.getItem('operador');
    if (!datos) {
        window.location.href = '/visitas/login.html';
        return null;
    }
    const operador = JSON.parse(datos);
    const pagina = document.body.dataset.page || '';

    // Validación de rol por página
    const rolesPermitidos = PAGINA_ROLES[pagina];
    if (rolesPermitidos && !rolesPermitidos.includes(operador.tipoUsuario)) {
        window.location.href = '/visitas/index.html';
        return null;
    }

    document.body.classList.add('role-' + operador.tipoUsuario);

    const name = document.getElementById('sidebarUserName');
    const role = document.getElementById('sidebarUserRole');
    if (name) name.textContent = operador.nombreCompleto;
    if (role) role.textContent = operador.tipoUsuario;

    // Inyectar menú canónico si el contenedor existe
    const nav = document.querySelector('.sidebar-nav');
    if (nav && nav.children.length === 0) {
        nav.innerHTML = MENU_ITEMS.map(item => `
            <a href="${item.href}" class="nav-item ${item.clase}${item.id === pagina ? ' active' : ''}">
                <span class="nav-icon"><i data-lucide="${item.icono}"></i></span>
                <span class="nav-text">${item.texto}</span>
            </a>`).join('');
        if (window.lucide) lucide.createIcons({ root: nav });
    }

    return operador;
}

function cerrarSesion() {
    const m = document.getElementById('modalCerrarSesion');
    if (m) m.style.display = 'flex';
}

// Drawer del sidebar: en móvil abre/cierra con overlay, en desktop colapsa.
// (Las páginas que definen su propio toggleSidebar lo respetan — misma lógica.)
function toggleSidebar() {
    const sidebar = document.getElementById('sidebar');
    const isMobile = window.innerWidth <= 1024;

    if (isMobile) {
        sidebar.classList.toggle('open');
        let overlay = document.getElementById('sidebarOverlay');
        if (!overlay) {
            overlay = document.createElement('div');
            overlay.id = 'sidebarOverlay';
            overlay.className = 'sidebar-overlay';
            overlay.onclick = () => toggleSidebar();
            document.body.appendChild(overlay);
        }
        overlay.classList.toggle('active', sidebar.classList.contains('open'));
    } else {
        sidebar.classList.toggle('collapsed');
        localStorage.setItem('sidebar-mini', sidebar.classList.contains('collapsed') ? '1' : '0');
    }
}

function confirmarCerrarSesion() {
    sessionStorage.removeItem('operador');
    window.location.href = '/visitas/login.html';
}
