// Offene Kundenanfragen vom Kontaktformular (Gmail). Abhaken bleibt im Widget, in Gmail ändert sich nichts.
const FULL = { maxWidth: "infinity", maxHeight: "infinity" };
const system = ({ ground = { light: "#FFFFFF", dark: "#1F1F1F" }, well = { light: "#F4F4F4", dark: "#2C2C2C" }, ink = { light: "#1A1A1A", dark: "#EFEFEF" }, gray = { light: "#1A1A1AB3", dark: "#EFEFEFB3" }, accent = ink, muted = { light: "#1A1A1A9E", dark: "#EFEFEF8C" } } = {}) => {
  const t = (s, font, weight, o = {}) => Text(String(s), { font, weight, color: ink, lineLimit: 1, ...o });
  return { well, ink, gray, accent, muted, t,
    root: { containerBackground: { linear: [ground, ground] }, tint: accent, color: ink, lineGap: 3, padding: 4, ...FULL } }; };
const DAY = 86400000;
const dayAt = (year, month, day) => Date.UTC(year, month - 1, day) / DAY;
const FORMATS = new Map(), formatOf = (locale, options) => { const key = locale + JSON.stringify(options); if (!FORMATS.has(key)) FORMATS.set(key, new Intl.DateTimeFormat(locale, options)); return FORMATS.get(key); };
const dayOf = (when, zone) => {
  if (typeof when === "string" && /^\d{4}-\d{2}-\d{2}([T ][\d:.]+)?$/.test(when)) return dayAt(+when.slice(0, 4), +when.slice(5, 7), +when.slice(8, 10));
  if (typeof when === "number" && Math.abs(when) < 1e7) return when;
  const date = new Date(typeof when === "number" && when >= 1e9 && when < 4e9 ? when * 1000 : when ?? NaN), p = {};
  if (isNaN(date)) return NaN;
  for (const { type, value } of formatOf("en-US", { timeZone: zone, year: "numeric", month: "numeric", day: "numeric" }).formatToParts(date)) p[type] = +value;
  return dayAt(p.year, p.month, p.day);
};
const midnights = (now, n = 3) => Array.from({ length: n }, (_, i) => { const d = new Date(now); return { at: new Date(d.getFullYear(), d.getMonth(), d.getDate() + i + 1).getTime() + 1000, state: {} }; });
const settingsOf = ctx => ctx.settings ?? Object.fromEntries(Object.entries(widget.settings).map(([key, s]) => [key, s.default]));

const { well, ink, gray, accent, muted, t, root } = system({
  ground: { light: "#FFFFFF", dark: "#12161C" }, well: { light: "#E3ECFA", dark: "#22324B" },
  ink: { light: "#14202E", dark: "#EEF2F7" }, gray: { light: "#14202EB3", dark: "#EEF2F7B3" },
  accent: { light: "#1F5FBF", dark: "#7FB0FF" }, muted: { light: "#14202E9E", dark: "#EEF2F78C" } });
const LEFT = { maxWidth: "infinity", frameAlign: "leading" };
const TOPICS = [["Website", "globe"], ["Social Media", "camera"], ["Mehr Anfragen", "trend-up"], ["Etwas anderes", "chat"]];
const iconOf = topic => (TOPICS.find(x => x[0] === topic) || TOPICS[3])[1];
const MAX = 24, EVERY = 15, LATE = (EVERY - 1) * 60000;
const str = v => (typeof v === "string" ? v : "");

// Betreff des Formulars: "Neue Anfrage: <Thema> (<Name>)". Eine andere Form des Ergebnisses ist ein Fehler, {} heißt "keine Mails".
const rowsOf = r => {
  const d = r.data;
  if (!d || typeof d !== "object" || (d.threads !== undefined && !Array.isArray(d.threads))) throw new Error("search_threads gave another shape");
  return (d.threads || []).map(th => {
    const m = (Array.isArray(th?.messages) ? th.messages : []).find(x => /^Neue Anfrage:/.test(str(x?.subject)));
    if (!m || !th.id) return null;
    const p = /^Neue Anfrage:\s*(.*?)\s*\((.*)\)\s*$/.exec(m.subject), url = str(th.viewUrl) || str(m.viewUrl);
    return { id: String(th.id), name: (p ? p[2] : "").slice(0, 60) || "Ohne Namen", topic: (p ? p[1] : m.subject.slice(13).trim()).slice(0, 30),
      ms: Date.parse(str(m.date)) || 0, url: url.startsWith("https://mail.google.com/") && url.length < 200 ? url : "" };
  }).filter(Boolean);
};
const isDone = (ctx, m) => ctx.state.done.includes(m.id);
const openOf = ctx => ctx.state.items.filter(m => !isDone(ctx, m));
const countOf = ctx => openOf(ctx).length + (ctx.state.more ? "+" : "");
const title = ctx => countOf(ctx) + (countOf(ctx) === "1" ? " offene Anfrage" : " offene Anfragen");
const ageOf = (ctx, ms) => {
  if (!ms) return "ohne Datum";
  const n = dayOf(ctx.now, ctx.timeZone) - dayOf(ms, ctx.timeZone);
  return n <= 0 ? "heute, " + formatOf("de-DE", { hour: "2-digit", minute: "2-digit", timeZone: ctx.timeZone }).format(new Date(ms)) : n === 1 ? "gestern" : "vor " + n + " Tagen";
};
const failedOf = ctx => !!ctx.loadError && ctx.now - ctx.state.at > LATE;
// Leerer Zustand: [groß, klein, Icon]
const emptyOf = ctx => failedOf(ctx) ? ["Keine Mails", "Nicht geladen", "cloud-slash"] : !ctx.state.at ? ["Anfragen", "Wird geladen", "envelope"] : ["Keine Anfragen", "Letzte " + settingsOf(ctx).daysBack + " Tage", "envelope-open"];

const refresh = (frameAlign = "topTrailing") => Button({ action: "refresh" }, Icon("arrow-clockwise", { label: "Aktualisieren", font: 17, color: gray, width: 32, height: 32, frameAlign }));
const hero = ctx => VStack({ align: "leading", spacing: 2 }, t("Offene Anfragen", 15, "regular", { color: gray }), t(countOf(ctx), 34, "bold", { color: accent, contentTransition: "numericText", accentable: true }));
// Eingang im Zeitraum, in gleich langen Abschnitten. Ein leerer Abschnitt ist ein Punkt.
const bars = (ctx, w, h, gap) => {
  const days = settingsOf(ctx).daysBack, n = Math.min(12, days), today = dayOf(ctx.now, ctx.timeZone), v = Array(n).fill(0);
  for (const m of ctx.state.items) { const back = today - dayOf(m.ms, ctx.timeZone); if (back >= 0 && back <= days) v[n - 1 - Math.min(n - 1, Math.floor(back * n / days))]++; }
  const bw = (w - gap * (n - 1)) / n, dot = Math.min(bw, 8), top = Math.max(1, ...v);
  return VStack({ align: "leading", spacing: 6, hidden: ctx.state.more },
    HStack({ align: "bottom", spacing: gap, width: w, height: h, label: "Eingang im Zeitraum" }, v.map(x => RoundedRectangle({ radius: Math.min(bw / 2, 5), privacy: true, fill: x ? accent : { color: ink, opacity: 0.2 }, width: bw, height: x ? Math.max(dot, x / top * h) : dot }))),
    t("Letzte " + days + " Tage", 13, "regular", { color: gray }));
};
const topics = ctx => {
  const cell = ([name, icon]) => HStack({ spacing: 8, height: 24, ...LEFT },
    t(name, 13, "regular", { color: gray, ...LEFT }), t(ctx.state.items.filter(m => iconOf(m.topic) === icon).length, 13, "semibold", { monospacedDigit: true }));
  return VStack({ align: "leading", spacing: 8, ...LEFT }, t("Nach Thema", 15, "semibold"),
    HStack({ spacing: 24, ...LEFT }, cell(TOPICS[0]), cell(TOPICS[1])), HStack({ spacing: 24, ...LEFT }, cell(TOPICS[2]), cell(TOPICS[3])));
};
const link = (m, o, ...kids) => m.url ? Link(m.url, HStack(o, kids)) : HStack(o, kids);
const check = (m, done) => Button({ action: "toggle", args: { id: m.id } }, Icon(done ? "check-circle" : "circle", { label: done ? "Erledigt" : "Offen", font: 20, style: done ? "fill" : "regular", color: accent, width: 36, height: 36, effect: { value: done }, frameAlign: "trailing" }));
const row = (ctx, m, rh, size) => {
  const done = isDone(ctx, m);
  return HStack({ spacing: 8, height: rh, ...LEFT },
    link(m, { spacing: 12, height: rh, ...LEFT },
      rh < 50 ? null : Icon(iconOf(m.topic), { label: "Anfrage", font: 20, color: done ? muted : accent, width: 36, height: 36, background: well, cornerRadius: 12 }),
      VStack({ align: "leading", spacing: size > 13 ? 6 : 4, ...LEFT },
        t(m.name, size, "semibold", { color: done ? muted : ink, privacy: true, lineLimit: rh >= 54 ? 2 : 1, textAlign: "leading", ...LEFT }),
        t(done ? "Erledigt" : m.topic + " · " + ageOf(ctx, m.ms), size, "regular", { color: done ? muted : gray, privacy: true, ...LEFT }))),
    check(m, done));
};
const list = (ctx, H, n, size, head) => List({ id: "anfragen", spacing: 0 }, head, ctx.state.items.map(m => row(ctx, m, Math.floor((H - 32) / n), size)));

widget = {
  layout: 2,
  settings: { daysBack: { title: "Tage zurück", type: "number", min: 7, max: 365, step: 1, default: 90, reload: true } },
  perSettings: ["items", "more", "at"],
  initialState: { items: [], more: false, at: 0, done: [] },
  refreshMinutes: EVERY,
  leftOut: { small: ["refresh"] },
  async load(ctx) {
    const days = settingsOf(ctx).daysBack;
    const all = rowsOf(await connector.call("search_threads", { query: 'from:web3forms.com subject:"Neue Anfrage" newer_than:' + days + "d", pageSize: MAX + 1 }));
    const s = ctx.state, rank = m => (s.done.includes(m.id) ? 1 : 0);
    s.items = all.slice(0, MAX).sort((a, b) => rank(a) - rank(b) || b.ms - a.ms);
    s.more = all.length > MAX;
    s.at = ctx.now;
  },
  timeline(ctx) { return midnights(ctx.now); },
  actions: {
    async refresh(ctx) { await widget.load(ctx); },
    toggle(ctx, a) {
      const d = ctx.state.done;
      ctx.state.done = d.includes(a.id) ? d.filter(x => x !== a.id) : [...d, a.id].slice(-200);
    },
  },
  lockScreen: {
    circular: ctx => VStack({ spacing: 0 }, Icon("envelope", { font: 17, label: "Offene Anfragen" }), t(ctx.state.at ? countOf(ctx) : "–", 20, "bold", { color: "primary", minScale: 0.6 })),
    rectangular: ctx => { const m = openOf(ctx)[0], e = emptyOf(ctx), o = { color: "primary", ...LEFT };
      return VStack({ align: "leading", spacing: 0, ...LEFT },
        ctx.state.items.length ? [t(title(ctx), 15, "semibold", o), m ? t(m.name, 15, "regular", { ...o, privacy: true }) : t("Alles erledigt", 15, "regular", o), m ? t(m.topic, 15, "regular", { ...o, color: "secondary", privacy: true }) : null]
          : [t(e[0], 15, "semibold", o), t(e[1], 15, "regular", { ...o, color: "secondary" })]); },
    inline: ctx => Text(ctx.state.items.length ? title(ctx) : emptyOf(ctx)[0], { lineLimit: 1 }),
  },
  extraWide: ctx => widget.render(ctx),
  render(ctx) {
    const f = ctx.family, s = ctx.state, small = f === "small", H = ctx.height - 40;
    if (!s.items.length) {
      const [big, note, icon] = emptyOf(ctx), tall = !small && f !== "medium";
      return ZStack({ ...root, align: "topTrailing" },
        VStack({ align: "leading", spacing: 2, ...FULL, frameAlign: "leading" },
          Icon(icon, { font: tall ? 96 : 44, style: "duotone", color: accent, fill: accent, margin: { bottom: tall ? 16 : 8 } }),
          t(note, 15, "regular", { color: gray }), t(big, small ? 17 : 28, "bold", { minScale: 0.7 })),
        small ? null : refresh());
    }
    if (small) {
      const rh = H - 32;
      return VStack(root, List({ id: "anfragen", spacing: 0 },
        Header({ height: 32 }, t(countOf(ctx) + " offen", 15, "semibold", { color: accent, contentTransition: "numericText", accentable: true, minScale: 0.8, ...LEFT })),
        s.items.map(m => { const done = isDone(ctx, m);
          return VStack({ align: "leading", spacing: 0, height: rh, ...LEFT },
            link(m, { height: 32, maxWidth: "infinity", frameAlign: "topLeading" }, t(m.name, 13, "semibold", { color: done ? muted : ink, privacy: true, ...LEFT })),
            t("Anfrage " + ageOf(ctx, m.ms), 13, "regular", { color: gray, privacy: true, margin: { top: -8 }, minScale: 0.8, ...LEFT }),
            Spacer({ minLength: 0 }),
            HStack({ spacing: 8, ...LEFT }, t(done ? "Erledigt" : "Offen", 13, "semibold", { color: accent, ...LEFT }), check(m, done))); })));
    }
    if (f === "medium") return ZStack({ ...root, align: "topTrailing" },
      list(ctx, H, 2, 13, Header({ height: 32, padding: { trailing: 32 } }, t(title(ctx), 15, "semibold", { contentTransition: "numericText", accentable: true, minScale: 0.8, ...LEFT }))),
      refresh("trailing"));
    const head = Header({ height: 32 }, t("Alle Anfragen", 17, "semibold", LEFT));
    if (f === "extraWide") { const w = (ctx.width - 72) / 2;
      return HStack({ ...root, spacing: 32, align: "top" },
        VStack({ align: "leading", spacing: 0, width: w, maxHeight: "infinity" }, hero(ctx), Spacer(), bars(ctx, w, 92, 8), Spacer(), topics(ctx)),
        ZStack({ align: "topTrailing", width: w, maxHeight: "infinity" }, list(ctx, H, 4, 15, Header({ height: 32, padding: { trailing: 32 } }, t("Alle Anfragen", 17, "semibold", LEFT))), refresh("trailing"))); }
    const xl = f === "extraLarge", top = 61, foot = xl ? 100 : 0;
    return VStack({ ...root, align: "leading", spacing: 0 },
      HStack({ align: "top", spacing: 0, height: top, ...LEFT }, hero(ctx), Spacer(), bars(ctx, 128, 36, 4), refresh()),
      VStack({ height: H - top - 8 - foot, margin: { top: 8 } }, list(ctx, H - top - 8 - foot, xl ? 5 : 4, 13, head)),
      xl ? VStack({ height: foot, frameAlign: "bottom", ...LEFT }, Spacer({ minLength: 0 }), topics(ctx)) : null);
  },
};
