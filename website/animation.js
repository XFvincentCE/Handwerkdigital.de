// ----------------------------------------------------------
// Animationen der Startseite (ohne Bibliothek)
//
//  1. Handy: Aufnahme -> Text -> Bericht -> PDF fliegt heraus
//  2. Schallwelle im Hero, ordnet sich zu geraden Zeilen
//  3. Scrollen: Uhr läuft, Sätze leuchten auf, Papier füllt sich
//
// Aktiv nur mit der Klasse "motion" am <html>. Meldet das Gerät
// "Bewegung reduzieren", bleibt alles ruhig, bis man es selbst einschaltet.
// ----------------------------------------------------------
(function () {
  const root = document.documentElement;
  const $ = function (id) { return document.getElementById(id); };
  const clamp = function (v, a, b) { return Math.min(b, Math.max(a, v)); };
  const bewegt = function () { return root.classList.contains('motion'); };

  const hero = $('hero');
  const phone = $('phone');
  const pauseBtn = $('phone-pause');
  const speech = $('phone-speech');
  const clock = $('phone-clock');
  const rows = phone.querySelectorAll('.sheet-row');

  // Text in einzelne Wörter zerlegen
  function woerter(el, text, klasse) {
    return text.trim().split(/\s+/).map(function (w) {
      const span = document.createElement('span');
      span.textContent = w;
      if (klasse) span.className = klasse;
      el.append(span, ' ');
      return span;
    });
  }

  // ---------- 1. Handy ----------
  const satz = speech.textContent;
  speech.textContent = '';
  const words = woerter(speech, satz);

  for (let i = 1; i <= 11; i++) {
    const edge = document.createElement('i');
    edge.className = 'edge';
    edge.style.setProperty('--i', i);
    phone.prepend(edge);
  }
  for (let i = 0; i < 27; i++) {
    const bar = document.createElement('i');
    const mitte = 1 - Math.abs(i - 13) / 15;
    bar.style.setProperty('--h', (0.25 + mitte * (0.45 + 0.3 * Math.abs(Math.sin(i * 2.3)))).toFixed(2));
    bar.style.animationDuration = 620 + (i * 137) % 480 + 'ms';
    bar.style.animationDelay = -((i * 211) % 900) + 'ms';
    $('phone-wave').append(bar);
  }

  // Zeitplan in Millisekunden
  const WORT_START = 1700;
  const WORT_TAKT = 200;
  const TEXT_ENDE = WORT_START + words.length * WORT_TAKT + 500;
  const BERICHT = TEXT_ENDE + 1200;
  const ZEILE_START = BERICHT + 400;
  const ZEILE_TAKT = 420;
  const TEILEN = ZEILE_START + rows.length * ZEILE_TAKT + 500;
  const GESENDET = TEILEN + 900;
  const ENDE = GESENDET + 4200;

  function zeichnen(t) {
    const step = t < TEXT_ENDE ? 'rec' : t < BERICHT ? 'create' : t < TEILEN ? 'doc' : 'share';
    if (phone.dataset.step !== step) phone.dataset.step = step;
    phone.classList.toggle('sent', t >= GESENDET);
    words.forEach(function (w, i) { w.classList.toggle('on', t >= WORT_START + i * WORT_TAKT); });
    rows.forEach(function (r, i) { r.classList.toggle('on', t >= ZEILE_START + i * ZEILE_TAKT); });
    const sek = '0:' + String(Math.floor(Math.min(t, TEXT_ENDE) / 1000)).padStart(2, '0');
    if (clock.textContent !== sek) clock.textContent = sek;
  }

  // ---------- 2. Schallwelle ----------
  const canvas = $('hero-wave');
  const ctx = canvas.getContext('2d');
  const LINIEN = 11;
  let breite = 0, hoehe = 0, mitteX = 0, mitteY = 0;
  let ordnung = 0; // 0 = Welle, 1 = gerade Zeilen

  function messen() {
    const dpr = Math.min(window.devicePixelRatio || 1, 1.5);
    const h = hero.getBoundingClientRect();
    const s = phone.closest('.stage').getBoundingClientRect();
    breite = h.width; hoehe = h.height;
    mitteX = s.left - h.left + s.width / 2;
    mitteY = s.top - h.top + s.height * 0.55;
    canvas.width = Math.round(breite * dpr);
    canvas.height = Math.round(hoehe * dpr);
    ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
    welle(uhr);
  }

  function welle(t) {
    if (!breite) return; // noch nicht gemessen
    ctx.clearRect(0, 0, breite, hoehe);
    // Zur Schrift hin ausblenden, damit sie gut lesbar bleibt
    const g = ctx.createLinearGradient(0, 0, breite, 0);
    const m = clamp(mitteX / breite, 0.3, 0.9);
    g.addColorStop(0, 'rgba(165,192,247,0)');
    g.addColorStop(m * 0.6, 'rgba(165,192,247,.1)');
    g.addColorStop(m, 'rgba(190,210,255,.75)');
    g.addColorStop(1, 'rgba(165,192,247,.3)');
    ctx.strokeStyle = g;
    ctx.lineWidth = 1.6;
    const s = t / 1000;
    for (let i = 0; i < LINIEN; i++) {
      const u = i - (LINIEN - 1) / 2;
      ctx.beginPath();
      for (let x = 0; x <= breite + 12; x += 12) {
        const d = (x - mitteX) / (breite * 0.34);
        const huelle = 24 + 150 * Math.exp(-d * d);
        const w = Math.sin(x * 0.0085 - s * 2.1 + i * 0.32) * 0.6 + Math.sin(x * 0.019 - s * 3.3 + i * 0.55) * 0.4;
        const y = mitteY + (1 - ordnung) * huelle * w * (0.45 + i / LINIEN) + ordnung * u * 44;
        if (x) ctx.lineTo(x, y); else ctx.moveTo(x, y);
      }
      ctx.stroke();
    }
  }

  // ---------- Gemeinsame Schleife für 1 und 2 ----------
  let zeit = 0, uhr = 0, letzter = 0, frame = 0;
  let sichtbar = true, pausiert = false;
  let zielX = 0, zielY = 0, istX = 0, istY = 0;

  function tick(jetzt) {
    const dt = Math.min(jetzt - letzter, 100); // große Sprünge begrenzen
    letzter = jetzt;
    zeit = (zeit + dt) % ENDE;
    uhr += dt;
    zeichnen(zeit);

    const ziel = zeit >= TEXT_ENDE && zeit < ENDE - 500 ? 1 : 0;
    ordnung += (ziel - ordnung) * (1 - Math.exp(-dt / 420));
    welle(uhr);

    // Handy neigt sich zur Maus
    const k = 1 - Math.exp(-dt / 160);
    istX += (zielX - istX) * k;
    istY += (zielY - istY) * k;
    phone.style.setProperty('--ry', (-19 + istX * 15).toFixed(2) + 'deg');
    phone.style.setProperty('--rx', (7 - istY * 11).toFixed(2) + 'deg');
    phone.style.setProperty('--glare', (Math.sin(uhr / 1500) * 55).toFixed(1) + '%');
    frame = requestAnimationFrame(tick);
  }

  function aktualisieren() {
    cancelAnimationFrame(frame);
    const an = bewegt();
    const laeuft = an && !pausiert && sichtbar;
    pauseBtn.hidden = false;
    pauseBtn.textContent = !an ? 'Animationen einschalten' : pausiert ? 'Animation abspielen' : 'Animation anhalten';
    phone.closest('.stage').classList.toggle('still', !laeuft);
    if (!an) { ordnung = 1; zeichnen(ENDE - 1); welle(uhr); }
    if (laeuft) {
      letzter = performance.now();
      frame = requestAnimationFrame(tick);
    }
  }

  hero.addEventListener('pointermove', function (e) {
    if (e.pointerType !== 'mouse') return;
    zielX = e.clientX / window.innerWidth - 0.5;
    zielY = e.clientY / window.innerHeight - 0.5;
  });
  hero.addEventListener('pointerleave', function () { zielX = zielY = 0; });

  pauseBtn.addEventListener('click', function () {
    if (!bewegt()) { // selbst eingeschaltet trotz "Bewegung reduzieren"
      root.classList.add('motion');
      zeit = 0;
      scrollen();
    } else {
      pausiert = !pausiert;
    }
    aktualisieren();
  });
  matchMedia('(prefers-reduced-motion: reduce)').addEventListener('change', function (e) {
    root.classList.toggle('motion', !e.matches);
    aktualisieren();
    scrollen();
  });

  // ---------- 3. Scrollen ----------
  const nav = document.querySelector('nav');
  const evening = $('evening');
  const bigClock = $('big-clock');
  const stunden = Array.from(evening.querySelectorAll('.hours li')).map(function (li) {
    const z = li.querySelector('time').textContent.split(':');
    return { li: li, min: z[0] * 60 + +z[1] };
  });

  const helfer = Array.from(document.querySelectorAll('.helper')).map(function (el) {
    const quote = el.querySelector('blockquote');
    const textNode = quote.lastChild;
    const text = textNode.textContent;
    textNode.remove();
    const paper = el.querySelector('.paper');
    paper.querySelectorAll('dl > div, li, p').forEach(function (z, n) {
      z.classList.add('line');
      z.style.setProperty('--n', n);
    });
    // Papier folgt leicht der Maus
    paper.addEventListener('pointermove', function (e) {
      if (e.pointerType !== 'mouse') return;
      const r = paper.getBoundingClientRect();
      paper.style.setProperty('--py', ((e.clientX - r.left) / r.width - 0.5) * 9 + 'deg');
      paper.style.setProperty('--px', (0.5 - (e.clientY - r.top) / r.height) * 7 + 'deg');
    });
    paper.addEventListener('pointerleave', function () {
      paper.style.removeProperty('--py');
      paper.style.removeProperty('--px');
    });
    return { el: el, quote: quote, paper: paper, words: woerter(quote, text, 'word'), max: 0 };
  });

  function scrollen() {
    const vh = window.innerHeight;
    nav.classList.toggle('scrolled', window.scrollY > 20);
    if (!bewegt()) return;

    // Uhr: zwischen den drei Uhrzeiten weiterlaufen, dabei wird es dunkel
    const er = evening.getBoundingClientRect();
    if (er.top < vh && er.bottom > 0) {
      const mitten = stunden.map(function (s) { const r = s.li.getBoundingClientRect(); return r.top + r.height / 2 - vh / 2; });
      let min = stunden[0].min;
      for (let i = 0; i < stunden.length - 1; i++) {
        const p = clamp(-mitten[i] / (mitten[i + 1] - mitten[i]), 0, 1);
        min += p * (stunden[i + 1].min - stunden[i].min);
      }
      min = Math.round(min);
      bigClock.textContent = Math.floor(min / 60) + ':' + String(min % 60).padStart(2, '0');
      evening.style.setProperty('--dusk', clamp(1 - (min - stunden[0].min) / 170, 0, 1).toFixed(3));
      let naechster = 0;
      mitten.forEach(function (m, i) { if (Math.abs(m) < Math.abs(mitten[naechster])) naechster = i; });
      stunden.forEach(function (s, i) { s.li.classList.toggle('now', i === naechster); });
    }

    // Sätze leuchten Wort für Wort auf, danach füllt sich das Papier
    helfer.forEach(function (h) {
      if (h.el.classList.contains('filled')) return;
      const r = h.quote.getBoundingClientRect();
      h.max = Math.max(h.max, clamp((vh * 0.92 - r.top) / (vh * 0.3), 0, 1));
      h.words.forEach(function (w, i) { w.classList.toggle('on', i < h.max * h.words.length); });
      if (h.max === 1 && h.paper.getBoundingClientRect().top < vh * 0.8) h.el.classList.add('filled');
    });

    const thread = $('thread');
    const tr = thread.getBoundingClientRect();
    thread.style.setProperty('--draw', clamp((vh * 0.9 - tr.top) / (vh * 0.55), 0, 1).toFixed(3));

    const main = $('benefit-main');
    if (main.getBoundingClientRect().bottom < vh * 0.85) main.classList.add('stamped');
  }

  let geplant = false;
  function planen() {
    if (geplant) return;
    geplant = true;
    requestAnimationFrame(function () { geplant = false; scrollen(); });
  }
  window.addEventListener('scroll', planen, { passive: true });
  window.addEventListener('resize', planen);

  // Einfaches Einblenden für den Rest
  const observer = new IntersectionObserver(function (entries) {
    entries.forEach(function (entry) {
      if (!entry.isIntersecting) return;
      entry.target.classList.add('visible');
      observer.unobserve(entry.target);
    });
  }, { threshold: 0.15 });
  if (bewegt()) {
    document.querySelectorAll('[data-reveal]').forEach(function (el) {
      el.classList.add('reveal');
      observer.observe(el);
    });
  }

  new IntersectionObserver(function (entries) {
    sichtbar = entries[entries.length - 1].isIntersecting;
    aktualisieren();
  }).observe(hero);
  new ResizeObserver(messen).observe(hero);

  zeichnen(0);
  aktualisieren();
  scrollen();
})();
