// ----------------------------------------------------------
// E-Mail direkt aus der KI-Büro-App verschicken (über Resend)
//
// Die App schickt Empfänger, Betreff und Text hierher. Die Funktion
// versendet die Mail über https://resend.com. Antworten des Kunden
// gehen an die E-Mail-Adresse des Betriebs (Reply-To).
//
// Benötigte Umgebungsvariablen (in Netlify eintragen, NICHT hier):
//   RESEND_API_KEY   – API-Schlüssel aus dem Resend-Konto
//   MAIL_ABSENDER    – Absenderadresse, z. B. angebote@handwerkdigital.de
//                      (Domain muss bei Resend bestätigt sein;
//                       zum Testen geht onboarding@resend.dev –
//                       dann aber nur an die eigene Resend-Adresse)
//   APP_SCHLUESSEL   – beliebiges Geheimwort, das auch in der App steht
//                      (Schutz gegen fremde Nutzung der Funktion)
// ----------------------------------------------------------

const EMAIL = /^[^\s@<>,;]+@[^\s@<>,;]+\.[^\s@<>,;]{2,}$/;

// Grenzen gegen Missbrauch
const MAX_BETREFF = 200;
const MAX_TEXT = 20000;

// Einfache Bremse pro Funktions-Instanz (kein perfekter Schutz)
const MAX_PRO_STUNDE = 30;
let fenster = { start: Date.now(), anzahl: 0 };

const CORS = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
  'Access-Control-Allow-Headers': 'Content-Type, X-App-Schluessel',
};

const antwort = (status, daten) =>
  new Response(JSON.stringify(daten), {
    status,
    headers: { ...CORS, 'Content-Type': 'application/json; charset=utf-8' },
  });

export default async (req) => {
  // Vorabanfrage des Browsers (CORS)
  if (req.method === 'OPTIONS') return new Response(null, { status: 204, headers: CORS });
  if (req.method !== 'POST') return antwort(405, { fehler: 'Nur POST erlaubt' });

  const schluessel = process.env.APP_SCHLUESSEL;
  const apiKey = process.env.RESEND_API_KEY;
  const absender = process.env.MAIL_ABSENDER;
  if (!schluessel || !apiKey || !absender) {
    return antwort(503, { fehler: 'Der Mailversand ist noch nicht eingerichtet.' });
  }
  if (req.headers.get('x-app-schluessel') !== schluessel) {
    return antwort(401, { fehler: 'Nicht berechtigt.' });
  }

  let d;
  try {
    d = await req.json();
  } catch {
    return antwort(400, { fehler: 'Ungültige Daten.' });
  }

  const an = String(d.an ?? '').trim();
  const betreff = String(d.betreff ?? '').trim();
  const text = String(d.text ?? '');
  const absenderName = String(d.absenderName ?? '').replace(/[<>"\r\n]/g, '').trim().slice(0, 80);
  const antwortAn = String(d.antwortAn ?? '').trim();

  if (!EMAIL.test(an)) return antwort(400, { fehler: 'Die E-Mail-Adresse des Empfängers ist ungültig.' });
  if (!betreff || betreff.length > MAX_BETREFF) return antwort(400, { fehler: 'Betreff fehlt oder ist zu lang.' });
  if (!text.trim() || text.length > MAX_TEXT) return antwort(400, { fehler: 'Text fehlt oder ist zu lang.' });
  if (antwortAn && !EMAIL.test(antwortAn)) return antwort(400, { fehler: 'Die Antwortadresse ist ungültig.' });

  // Bremse
  if (Date.now() - fenster.start > 3600_000) fenster = { start: Date.now(), anzahl: 0 };
  if (++fenster.anzahl > MAX_PRO_STUNDE) {
    return antwort(429, { fehler: 'Zu viele E-Mails in kurzer Zeit. Bitte später erneut versuchen.' });
  }

  const mail = {
    from: absenderName ? `${absenderName} <${absender}>` : absender,
    to: [an],
    subject: betreff,
    text,
  };
  if (antwortAn) mail.reply_to = antwortAn;

  let res;
  try {
    res = await fetch('https://api.resend.com/emails', {
      method: 'POST',
      headers: { Authorization: `Bearer ${apiKey}`, 'Content-Type': 'application/json' },
      body: JSON.stringify(mail),
    });
  } catch {
    return antwort(502, { fehler: 'Der Mail-Dienst ist gerade nicht erreichbar.' });
  }

  if (!res.ok) {
    let meldung = '';
    try {
      meldung = (await res.json()).message ?? '';
    } catch {}
    console.error('Resend-Fehler', res.status, meldung);
    return antwort(502, { fehler: 'Die E-Mail konnte nicht versendet werden.', details: meldung });
  }

  const { id } = await res.json().catch(() => ({}));
  return antwort(200, { ok: true, id });
};
