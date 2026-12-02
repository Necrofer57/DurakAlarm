(() => {
  const root = document.documentElement;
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
    document.querySelectorAll("[data-theme-toggle]").forEach((btn) => {
      btn.setAttribute("aria-label", isDark ? "Açık temaya geç" : "Koyu temaya geç");
      btn.setAttribute("title", isDark ? "Açık Tema" : "Koyu Tema");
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

  const stops = {
    kadikoy: { name: "Kadıköy İskele", dist: "4,2 km kaldı", top: "48%", left: "58%" },
    mecidiyekoy: { name: "Mecidiyeköy Metrobüs", dist: "6,8 km kaldı", top: "38%", left: "46%" },
    besiktas: { name: "Beşiktaş Meydan", dist: "2,9 km kaldı", top: "54%", left: "50%" },
  };

  function formatMeters(meters) {
    if (meters < 1000) return `${meters} m`;
    const km = (meters / 1000).toFixed(1).replace(".", ",").replace(",0", "");
    return `${km} km`;
  }

  function updateGeofenceVisuals() {
    if (!radiusSlider || !alarmRing || !prealertRing || !radiusLabel) return;
    const meters = Number(radiusSlider.value);
    radiusLabel.textContent = formatMeters(meters);

    // Map 250..2000 m -> 56..156 px diameter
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
      const key = chip.getAttribute("data-demo-stop");
      const stop = stops[key];
      if (!stop) return;
      document.querySelectorAll("[data-demo-stop]").forEach((c) => c.classList.remove("active"));
      chip.classList.add("active");
      if (stopTitle) stopTitle.textContent = stop.name;
      if (stopDist) stopDist.textContent = stop.dist;
      if (ringingTitle) ringingTitle.textContent = stop.name;
      if (anchor) {
        anchor.style.top = stop.top;
        anchor.style.left = stop.left;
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
