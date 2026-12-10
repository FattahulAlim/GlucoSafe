/* Pengelola tema Light/Dark dan visibilitas sandi GlucoSafe (CSP-safe) */

(function () {
  const STORAGE_KEY = "glucosafe-admin-theme";

  function applyTheme(theme) {
    const normalized = theme === "dark" ? "dark" : "light";
    document.documentElement.setAttribute("data-theme", normalized);
    const btn = document.getElementById("theme-toggle-btn");
    const label = document.getElementById("theme-toggle-label");
    if (btn) {
      btn.setAttribute("aria-pressed", normalized === "dark" ? "true" : "false");
    }
    if (label) {
      label.textContent = normalized === "dark" ? "Terang" : "Gelap";
    }
  }

  function initTheme() {
    let saved = "light";
    try {
      const stored = window.localStorage.getItem(STORAGE_KEY);
      if (stored === "dark" || stored === "light") {
        saved = stored;
      }
    } catch (_) {
      saved = "light";
    }
    applyTheme(saved);

    const toggleBtn = document.getElementById("theme-toggle-btn");
    if (toggleBtn) {
      toggleBtn.addEventListener("click", function () {
        const current = document.documentElement.getAttribute("data-theme");
        const next = current === "dark" ? "light" : "dark";
        applyTheme(next);
        try {
          window.localStorage.setItem(STORAGE_KEY, next);
        } catch (_) {}
      });
    }
  }

  function initPasswordToggles() {
    document.querySelectorAll("[data-toggle-password]").forEach(function (btn) {
      btn.addEventListener("click", function () {
        const targetId = btn.getAttribute("data-toggle-password");
        const input = targetId ? document.getElementById(targetId) : null;
        if (!input) return;
        const isHidden = input.type === "password";
        input.type = isHidden ? "text" : "password";
        btn.setAttribute("aria-pressed", isHidden ? "true" : "false");
        btn.setAttribute("aria-label", isHidden ? "Sembunyikan kata sandi" : "Tampilkan kata sandi");
      });
    });
  }

  document.addEventListener("DOMContentLoaded", function () {
    initTheme();
    initPasswordToggles();
  });
})();
