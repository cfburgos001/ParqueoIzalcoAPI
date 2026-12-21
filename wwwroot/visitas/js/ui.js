// =============================================
// UI COMPARTIDA — toast, skeletons, empty states
// y cierre de modales (ESC / click fuera).
// Incluir en todas las páginas internas:
//   <script src="/visitas/js/ui.js?v=X"></script>
// =============================================

// ── Iconos lucide en contenido inyectado por JS ──
function refrescarIconos(root) {
    if (window.lucide) lucide.createIcons(root ? { root } : undefined);
}

// ── Toast — fuente única (antes duplicado por página) ──
const TOAST_ICONOS = {
    success: 'check-circle-2',
    error: 'x-circle',
    warning: 'alert-triangle',
    info: 'info'
};

function mostrarToast(mensaje, tipo = 'info') {
    let c = document.getElementById('toastContainer');
    if (!c) {
        c = document.createElement('div');
        c.id = 'toastContainer';
        c.className = 'toast-container';
        document.body.appendChild(c);
    }
    const t = document.createElement('div');
    t.className = `toast toast-${tipo}`;
    t.innerHTML = `<i data-lucide="${TOAST_ICONOS[tipo] || 'info'}"></i><span></span>`;
    t.querySelector('span').textContent = mensaje;
    c.appendChild(t);
    refrescarIconos(t);
    setTimeout(() => {
        t.style.opacity = '0';
        t.style.transform = 'translateX(100px)';
        t.style.transition = 'all 0.3s ease';
        setTimeout(() => t.remove(), 300);
    }, 3500);
}

// Alias para páginas que llaman toast(...)
const toast = mostrarToast;

// ── Skeleton loaders — shimmer mientras carga ──
// Devuelve <tr>s con barras animadas (cols = n° de celdas)
function filasSkeleton(cols, filas = 5) {
    const celdas = '<td><div class="skel-bar"></div></td>'.repeat(cols);
    return `<tr class="skel-row">${celdas}</tr>`.repeat(filas);
}

// ── Empty states — ícono + título + sugerencia ──
function htmlEstadoVacio(icono, titulo, sub = '') {
    return `<div class="empty-state">
        <div class="empty-icon"><i data-lucide="${icono}"></i></div>
        <p class="empty-titulo">${titulo}</p>
        ${sub ? `<p class="empty-sub">${sub}</p>` : ''}
    </div>`;
}

// Vacío dentro de tabla (colspan = ancho de la tabla)
function filaVacia(colspan, icono, titulo, sub = '') {
    return `<tr><td colspan="${colspan}" class="empty-row">${htmlEstadoVacio(icono, titulo, sub)}</td></tr>`;
}

// ── Count-up — anima un valor numérico en el DOM ──
// Recuerda el último valor mostrado por elemento (el.__valorActual),
// así los refreshes en vivo animan desde donde quedó.
function animarNumero(el, valorFinal, fmt = v => v, durMs = 650) {
    if (!el) return;
    const desde = Number(el.__valorActual ?? 0);
    const hasta = Number(valorFinal) || 0;
    el.__valorActual = hasta;
    if (desde === hasta) { el.textContent = fmt(hasta); return; }
    const t0 = performance.now();
    (function frame(t) {
        const p = Math.min(1, (t - t0) / durMs);
        const e = 1 - Math.pow(1 - p, 3);   // easeOutCubic
        el.textContent = fmt(desde + (hasta - desde) * e);
        if (p < 1) requestAnimationFrame(frame);
        else el.textContent = fmt(hasta);
    })(t0);
}

// ── Mini-sidebar — restaurar preferencia + botón de colapso (solo desktop) ──
document.addEventListener('DOMContentLoaded', () => {
    if (window.innerWidth > 1024 && localStorage.getItem('sidebar-mini') === '1') {
        document.getElementById('sidebar')?.classList.add('collapsed');
    }
    // Botón « dentro del sidebar-header — alternativa visible al ☰ del topbar
    const header = document.querySelector('.sidebar .sidebar-header');
    if (header && !header.querySelector('.btn-collapse-nav')) {
        const btn = document.createElement('button');
        btn.className = 'btn-collapse-nav';
        btn.title = 'Contraer menú';
        btn.innerHTML = '<i data-lucide="chevrons-left"></i>';
        btn.onclick = () => {
            toggleSidebar();
            btn.title = document.getElementById('sidebar')?.classList.contains('collapsed')
                ? 'Expandir menú' : 'Contraer menú';
        };
        header.appendChild(btn);
        refrescarIconos(header);
    }
});

// ── Modales ──
function cerrarModal(id) {
    const m = document.getElementById(id);
    if (m) m.style.display = 'none';
}

// ESC cierra el modal visible más reciente
document.addEventListener('keydown', e => {
    if (e.key !== 'Escape') return;
    let visible = null;
    document.querySelectorAll('.modal-overlay').forEach(o => {
        if (getComputedStyle(o).display !== 'none') visible = o;
    });
    if (visible) visible.style.display = 'none';
});

// Click en el fondo (backdrop) cierra el modal
document.addEventListener('click', e => {
    if (e.target.classList && e.target.classList.contains('modal-overlay')) {
        e.target.style.display = 'none';
    }
});
