// =============================================
// TEMA CLARO / OSCURO
// Prioridad: elección del usuario (localStorage)
//            > default del sitio (TemaUI en BD)
//            > 'claro'
// Se ejecuta síncrono en <head>: setea data-theme
// en <html> antes de pintar (sin flash).
// =============================================
(function () {
    const KEY = 'tema-ui';
    const pref = localStorage.getItem(KEY);
    window.__temaManual = (pref === 'claro' || pref === 'oscuro');
    document.documentElement.dataset.theme = window.__temaManual ? pref : 'claro';
})();

// Aplica el default del sitio SOLO si el usuario no eligió manualmente.
// La llama site-config.js al cargar IOT_ControlDeSitio.
function setTemaDesdeSitio(temaUI) {
    if (window.__temaManual) return;
    const t = (temaUI || '').toUpperCase();
    document.documentElement.dataset.theme = (t === 'OSCURO') ? 'oscuro' : 'claro';
    pintarIconoTema();
    refrescarColoresDeTema();
}

function toggleTema() {
    const actual = document.documentElement.dataset.theme === 'oscuro' ? 'oscuro' : 'claro';
    const nuevo = actual === 'oscuro' ? 'claro' : 'oscuro';
    document.documentElement.dataset.theme = nuevo;
    localStorage.setItem('tema-ui', nuevo);
    window.__temaManual = true;
    pintarIconoTema();
    refrescarColoresDeTema();
}

// Un solo ícono que refleja el tema al que se cambiaría
function pintarIconoTema() {
    const btn = document.getElementById('btnTema');
    if (!btn) return;
    const oscuro = document.documentElement.dataset.theme === 'oscuro';
    btn.innerHTML = `<i data-lucide="${oscuro ? 'sun' : 'moon'}"></i>`;
    if (window.lucide) lucide.createIcons({ root: btn });
}

// Re-aplica el color primario del sitio (en claro el brand-400 debe ser más oscuro)
function refrescarColoresDeTema() {
    if (typeof reaplicarColorPrimario === 'function') reaplicarColorPrimario();
}

// Inyecta el botón sol/luna en el header (o flotante si no hay header — login)
document.addEventListener('DOMContentLoaded', () => {
    const btn = document.createElement('button');
    btn.className = 'btn-tema';
    btn.id = 'btnTema';
    btn.type = 'button';
    btn.title = 'Cambiar tema';
    btn.setAttribute('aria-label', 'Cambiar tema');
    btn.onclick = toggleTema;

    const headerRight = document.querySelector('.header-right');
    if (headerRight) {
        headerRight.insertBefore(btn, headerRight.firstChild);
    } else {
        btn.classList.add('btn-tema-flotante');
        document.body.appendChild(btn);
    }

    pintarIconoTema();
});
