(() => {
  const root = document.documentElement;
  const isTr = (root.lang || "").toLowerCase().startsWith("tr");
  const storageKey = "durakalarm-theme";

  function applyTheme(theme) {
    if (theme === "dark" || theme === "light") {
      root.setAttribute("data-theme", theme);
    } else {
      root.removeAttribute("data-theme");
    }
    updateThemeButtons();
  }

  function effectiveTheme() {
    const explicit = root.getAttribute("data-theme");
    if (explicit) return explicit;
    return window.matchMedia && window.matchMedia("(prefers-color-scheme: dark)").matches
      ? "dark"
      : "light";
  }

  function updateThemeButtons() {
    const isDark = effectiveTheme() === "dark";
    const label = isTr
      ? (isDark ? "Açık temaya geç" : "Koyu temaya geç")
      : (isDark ? "Switch to light theme" : "Switch to dark theme");
    const title = isTr
      ? (isDark ? "Açık Tema" : "Koyu Tema")
      : (isDark ? "Light Theme" : "Dark Theme");

    document.querySelectorAll("[data-theme-toggle]").forEach((btn) => {
      btn.setAttribute("aria-label", label);
      btn.setAttribute("title", title);
      const sun = btn.querySelector("[data-icon-sun]");
      const moon = btn.querySelector("[data-icon-moon]");
      if (sun && moon) {
        sun.style.display = isDark ? "block" : "none";
        moon.style.display = isDark ? "none" : "block";
      }
    });
  }

  const savedTheme = localStorage.getItem(storageKey);
  if (savedTheme) {
    applyTheme(savedTheme);
  } else {
    updateThemeButtons();
  }

  document.querySelectorAll("[data-theme-toggle]").forEach((btn) => {
    btn.addEventListener("click", () => {
      const next = effectiveTheme() === "dark" ? "light" : "dark";
      localStorage.setItem(storageKey, next);
      applyTheme(next);
    });
  });

  // Language Switcher (sets cookie for Vercel edge geo-routing override and navigates to clean URL)
  function cleanTargetPath() {
    let path = window.location.pathname || "/";
    if (path === "/tr" || path === "/tr/" || path === "/en" || path === "/en/") {
      path = "/";
    } else if (path.startsWith("/tr/") || path.startsWith("/en/")) {
      path = path.slice(3) || "/";
    }
    if (path.endsWith("/index.html")) {
      path = path.slice(0, -"/index.html".length) || "/";
    } else if (path.endsWith(".html")) {
      path = path.slice(0, -".html".length) || "/";
    }
    if (path === "/404") {
      path = "/";
    }
    return path;
  }

  document.querySelectorAll("[data-lang-switch]").forEach((btn) => {
    btn.addEventListener("click", (e) => {
      const targetLang = btn.getAttribute("data-lang-switch");
      if (targetLang !== "tr" && targetLang !== "en") return;
      e.preventDefault();
      document.cookie = `durakalarm_lang=${targetLang}; path=/; max-age=31536000; SameSite=Lax`;
      const target = cleanTargetPath();
      if (target === window.location.pathname && !window.location.search && !window.location.hash) {
        window.location.reload();
      } else {
        window.location.assign(target);
      }
    });
  });

  // Mobile Menu
  const menuBtn = document.querySelector("[data-mobile-menu-btn]");
  const drawer = document.querySelector("[data-mobile-drawer]");
  if (menuBtn && drawer) {
    menuBtn.addEventListener("click", () => {
      const isOpen = drawer.classList.toggle("open");
      menuBtn.setAttribute("aria-expanded", String(isOpen));
    });
    drawer.querySelectorAll("a").forEach((link) => {
      link.addEventListener("click", () => {
        drawer.classList.remove("open");
        menuBtn.setAttribute("aria-expanded", "false");
      });
    });
  }

  // FAQ Accordion
  document.querySelectorAll(".faq-trigger").forEach((trigger) => {
    trigger.addEventListener("click", () => {
      const item = trigger.closest(".faq-item");
      if (!item) return;
      const isOpen = item.classList.toggle("open");
      trigger.setAttribute("aria-expanded", String(isOpen));
    });
  });

  // Interactive iPhone Geofence Demo (index.html)
  const radiusSlider = document.getElementById("demo-radius");
  const radiusLabel = document.getElementById("demo-radius-label");
  const prealertCheckbox = document.getElementById("demo-prealert");
  const alarmRing = document.getElementById("demo-alarm-ring");
  const prealertRing = document.getElementById("demo-prealert-ring");
  const anchor = document.getElementById("demo-anchor");
  const stopTitle = document.getElementById("demo-stop-title");
  const stopDist = document.getElementById("demo-stop-dist");
  const testBtn = document.getElementById("demo-test-btn");
  const stopBtn = document.getElementById("demo-stop-btn");
  const ringingOverlay = document.getElementById("demo-ringing-overlay");
  const ringingTitle = document.getElementById("demo-ringing-title");

  function formatMeters(meters) {
    if (meters < 1000) return `${meters} m`;
    const km = (meters / 1000).toFixed(1).replace(/\.0$/, "");
    return `${isTr ? km.replace(".", ",") : km} km`;
  }

  function updateGeofenceVisuals() {
    if (!radiusSlider || !alarmRing || !prealertRing || !radiusLabel) return;
    const meters = Number(radiusSlider.value);
    radiusLabel.textContent = formatMeters(meters);

    const innerSize = 56 + ((meters - 250) / (2000 - 250)) * 100;
    const outerSize = innerSize + 54;

    alarmRing.style.width = `${innerSize}px`;
    alarmRing.style.height = `${innerSize}px`;
    prealertRing.style.width = `${outerSize}px`;
    prealertRing.style.height = `${outerSize}px`;

    if (prealertCheckbox) {
      prealertRing.classList.toggle("hidden", !prealertCheckbox.checked);
    }
  }

  if (radiusSlider) {
    radiusSlider.addEventListener("input", updateGeofenceVisuals);
    updateGeofenceVisuals();
  }

  if (prealertCheckbox) {
    prealertCheckbox.addEventListener("change", updateGeofenceVisuals);
  }

  document.querySelectorAll("[data-demo-stop]").forEach((chip) => {
    chip.addEventListener("click", () => {
      const name = chip.getAttribute("data-stop-name");
      const dist = chip.getAttribute("data-stop-dist");
      const top = chip.getAttribute("data-stop-top");
      const left = chip.getAttribute("data-stop-left");
      if (!name) return;

      document.querySelectorAll("[data-demo-stop]").forEach((c) => c.classList.remove("active"));
      chip.classList.add("active");
      if (stopTitle) stopTitle.textContent = name;
      if (stopDist && dist) stopDist.textContent = dist;
      if (ringingTitle) ringingTitle.textContent = name;
      if (anchor && top && left) {
        anchor.style.top = top;
        anchor.style.left = left;
      }
    });
  });

  if (testBtn && ringingOverlay) {
    testBtn.addEventListener("click", () => {
      ringingOverlay.classList.add("active");
    });
  }

  if (stopBtn && ringingOverlay) {
    stopBtn.addEventListener("click", () => {
      ringingOverlay.classList.remove("active");
    });
  }
})();
