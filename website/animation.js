// ----------------------------------------------------------
// Handy-Animation im Hero und sanftes Einblenden beim Scrollen
//
// Ohne JavaScript oder bei "Bewegung reduzieren" zeigt das Handy
// einfach den fertigen Bericht (data-step="share" im HTML).
// ----------------------------------------------------------
(function () {
  const wenigBewegung = window.matchMedia('(prefers-reduced-motion: reduce)');

  // ---------- Handy ----------
  const phone = document.getElementById('phone');
  const pauseBtn = document.getElementById('phone-pause');
  const speech = document.getElementById('phone-speech');
  const wave = document.getElementById('phone-wave');
  const clock = document.getElementById('phone-clock');
  const rows = phone.querySelectorAll('.sheet-row');

  // Gesprochenen Satz in einzelne Wörter zerlegen
  const words = speech.textContent.trim().split(/\s+/).map(function (word) {
    const span = document.createElement('span');
    span.textContent = word;
    return span;
  });
  speech.textContent = '';
  words.forEach(function (span) { speech.append(span, ' '); });

  // Balken der Tonwelle
  for (let i = 0; i < 27; i++) {
    const bar = document.createElement('i');
    const mitte = 1 - Math.abs(i - 13) / 15;
    bar.style.setProperty('--h', (0.25 + mitte * (0.45 + 0.3 * Math.abs(Math.sin(i * 2.3)))).toFixed(2));
    bar.style.animationDuration = 620 + (i * 137) % 480 + 'ms';
    bar.style.animationDelay = -((i * 211) % 900) + 'ms';
    wave.append(bar);
  }

  // Zeitplan in Millisekunden
  const WORT_START = 1500;
  const WORT_TAKT = 210;
  const TEXT_ENDE = WORT_START + words.length * WORT_TAKT + 500;
  const BERICHT = TEXT_ENDE + 1300;
  const ZEILE_START = BERICHT + 500;
  const ZEILE_TAKT = 520;
  const TEILEN = ZEILE_START + rows.length * ZEILE_TAKT + 500;
  const ENDE = TEILEN + 3600;

  let zeit = 0;
  let letzter = 0;
  let frame = 0;
  let sichtbar = true;
  let pausiert = false;

  function zeichnen(t) {
    const step = t < TEXT_ENDE ? 'rec' : t < BERICHT ? 'create' : t < TEILEN ? 'doc' : 'share';
    if (phone.dataset.step !== step) phone.dataset.step = step;

    words.forEach(function (w, i) { w.classList.toggle('on', t >= WORT_START + i * WORT_TAKT); });
    rows.forEach(function (r, i) { r.classList.toggle('on', t >= ZEILE_START + i * ZEILE_TAKT); });

    const sek = '0:' + String(Math.floor(Math.min(t, TEXT_ENDE) / 1000)).padStart(2, '0');
    if (clock.textContent !== sek) clock.textContent = sek;
  }

  function tick(jetzt) {
    // Große Sprünge (z. B. nach einem Tabwechsel) begrenzen
    zeit = (zeit + Math.min(jetzt - letzter, 100)) % ENDE;
    letzter = jetzt;
    zeichnen(zeit);
    frame = requestAnimationFrame(tick);
  }

  function aktualisieren() {
    cancelAnimationFrame(frame);
    const statisch = wenigBewegung.matches;
    const laeuft = !statisch && !pausiert && sichtbar;

    pauseBtn.hidden = statisch;
    pauseBtn.textContent = pausiert ? 'Animation abspielen' : 'Animation anhalten';
    phone.classList.toggle('still', !laeuft);

    if (statisch) zeichnen(ENDE - 1);
    if (laeuft) {
      letzter = performance.now();
      frame = requestAnimationFrame(tick);
    }
  }

  pauseBtn.addEventListener('click', function () {
    pausiert = !pausiert;
    aktualisieren();
  });
  wenigBewegung.addEventListener('change', aktualisieren);

  if ('IntersectionObserver' in window) {
    new IntersectionObserver(function (entries) {
      sichtbar = entries[entries.length - 1].isIntersecting;
      aktualisieren();
    }).observe(phone);
  }

  zeichnen(0);
  aktualisieren();

  // ---------- Navigation bekommt beim Scrollen einen Hintergrund ----------
  const nav = document.querySelector('nav');
  function updateNav() { nav.classList.toggle('scrolled', window.scrollY > 20); }
  window.addEventListener('scroll', updateNav, { passive: true });
  updateNav();

  // ---------- Einblenden beim Scrollen ----------
  if ('IntersectionObserver' in window && !wenigBewegung.matches) {
    const observer = new IntersectionObserver(function (entries) {
      entries.forEach(function (entry) {
        if (!entry.isIntersecting) return;
        entry.target.classList.add('visible');
        observer.unobserve(entry.target);
      });
    }, { threshold: 0.15 });

    document.querySelectorAll('[data-reveal]').forEach(function (el) {
      el.classList.add('reveal');
      observer.observe(el);
    });
  }
})();
