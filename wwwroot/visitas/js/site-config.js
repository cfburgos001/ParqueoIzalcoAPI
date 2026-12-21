// =============================================
// CONFIGURACIÓN DINÁMICA DEL SITIO
// Se carga una sola vez al iniciar cualquier página
// y aplica el nombre/datos de la empresa en toda la UI
// =============================================

let sitioConfig = null;

async function cargarConfigSitio() {
    try {
        const res = await fetch('/api/sitio');
        const data = await res.json();
        if (data.exitoso && data.data) {
            sitioConfig = data.data;
            aplicarConfigSitio(sitioConfig);
        }
    } catch (e) {
        console.warn('No se pudo cargar config del sitio:', e);
    }
}

// Título del tab: "{Sección} — {Nombre del sitio}".
// La sección sale de <body data-seccion="…"> o de setTituloSeccion() (index cambia al navegar).
function seccionTitulo() {
    return window.__tituloSeccion || document.body?.dataset.seccion || '';
}

function setTituloSeccion(txt) {
    window.__tituloSeccion = txt;
    if (sitioConfig) {
        document.title = txt ? `${txt} — ${sitioConfig.nombreComercial}` : `${sitioConfig.nombreComercial} — Control de Parqueo`;
    }
}

function aplicarConfigSitio(cfg) {
    if (!cfg) return;

    // ── Título del navegador (tab) ──
    const seccion = seccionTitulo();
    document.title = seccion ? `${seccion} — ${cfg.nombreComercial}` : `${cfg.nombreComercial} — Control de Parqueo`;

    // ── Color primario (CSS variable) ──
    reaplicarColorPrimario();

    // ── Tema claro/oscuro por default del sitio (si el usuario no eligió) ──
    if (typeof setTemaDesdeSitio === 'function') setTemaDesdeSitio(cfg.temaUI);

    // ── Sidebar: nombre de la empresa ──
    const sidebarTitle = document.getElementById('sidebarTitle');
    if (sidebarTitle) sidebarTitle.textContent = cfg.nombreComercial.toUpperCase();

    const sidebarSubtitle = document.getElementById('sidebarSubtitle');
    if (sidebarSubtitle) sidebarSubtitle.textContent = cfg.slogan || 'Sistema de Parqueo';

    // ── Login: nombre en el logo box ──
    const logoName = document.querySelector('.logo-name');
    if (logoName) logoName.textContent = cfg.nombreComercial;

    const logoSub = document.querySelector('.logo-sub');
    if (logoSub) logoSub.textContent = cfg.slogan || '';

    // ── Logo (si hay URL) ──
    if (cfg.logoUrl) {
        const logoBox = document.querySelector('.logo-box, .sidebar-logo');
        if (logoBox) {
            logoBox.innerHTML = `<img src="${cfg.logoUrl}" 
                style="width:100%;height:100%;object-fit:contain;border-radius:inherit;" 
                alt="${cfg.nombreComercial}">`;
        }
    }

    // ── Elementos con data-sitio-field ──
    document.querySelectorAll('[data-sitio-field]').forEach(el => {
        const field = el.dataset.sitioField;
        const val = cfg[field];
        if (val !== undefined && val !== null) el.textContent = val;
    });
}

// Aplica colorPrimario del sitio a las variables brand.
// En tema claro el brand-400 se usa para texto → va más oscuro (-20);
// en oscuro va más claro (+20). Se re-llama al cambiar de tema.
function reaplicarColorPrimario() {
    if (!sitioConfig?.colorPrimario) return;
    const esClaro = document.documentElement.dataset.theme !== 'oscuro';
    document.documentElement.style.setProperty('--brand-500', sitioConfig.colorPrimario);
    document.documentElement.style.setProperty('--brand-600', ajustarColor(sitioConfig.colorPrimario, -20));
    document.documentElement.style.setProperty('--brand-400', ajustarColor(sitioConfig.colorPrimario, esClaro ? -20 : +20));
}

// Oscurece o aclara un color hex en N puntos (simple, sin dependencias)
function ajustarColor(hex, delta) {
    hex = hex.replace('#', '');
    let r = parseInt(hex.substring(0, 2), 16);
    let g = parseInt(hex.substring(2, 4), 16);
    let b = parseInt(hex.substring(4, 6), 16);
    r = Math.min(255, Math.max(0, r + delta));
    g = Math.min(255, Math.max(0, g + delta));
    b = Math.min(255, Math.max(0, b + delta));
    return `#${r.toString(16).padStart(2, '0')}${g.toString(16).padStart(2, '0')}${b.toString(16).padStart(2, '0')}`;
}

// Helpers para que los reportes usen los datos del sitio
function getSitioNombreComercial() {
    return sitioConfig?.nombreComercial ?? 'Parqueo IOT';
}
function getSitioRazonSocial() {
    return sitioConfig?.razonSocial ?? 'Parqueo IOT, S.A. DE C.V.';
}
function getSitioFooter() {
    const cfg = sitioConfig;
    if (!cfg) return '';
    const partes = [cfg.nombreComercial];
    if (cfg.direccion) partes.push(cfg.direccion);
    if (cfg.telefono) partes.push('Tel: ' + cfg.telefono);
    if (cfg.email) partes.push(cfg.email);
    return partes.join(' | ');
}
function getSitioEncabezadoPDF() {
    const cfg = sitioConfig;
    if (!cfg) return { linea1: '', linea2: '', linea3: '' };
    return {
        linea1: cfg.razonSocial,
        linea2: cfg.giroActividad ?? '',
        linea3: [cfg.direccion, cfg.municipio, cfg.departamento].filter(Boolean).join(', ')
    };
}