import 'package:flutter/material.dart';

// ------------------------------------------------------------
// Die drei KI-Assistenten und eine simulierte "KI".
//
// In dieser Demo gibt es KEINE echte KI:
// - Für die Beispiele von der Website gibt es fertig formulierte Ergebnisse.
// - Eigener Text wird mit einfachen Regeln in Felder/Positionen zerlegt.
// Später ersetzt ein Aufruf an eine echte KI die Funktion [kiErstellen].
// ------------------------------------------------------------

enum AssistentTyp { angebot, bericht, email }

class Assistent {
  const Assistent({
    required this.typ,
    required this.titel,
    required this.kurz,
    required this.beschreibung,
    required this.icon,
    required this.farbe,
    required this.ergebnisLabel,
    required this.beispiele,
  });

  final AssistentTyp typ;
  final String titel;
  final String kurz;
  final String beschreibung;
  final IconData icon;
  final Color farbe;
  final String ergebnisLabel;
  final List<Beispiel> beispiele;
}

class Beispiel {
  const Beispiel(this.name, this.eingabe, this.ergebnis);

  final String name;
  final String eingabe;
  final Ergebnis ergebnis;
}

class Ergebnis {
  const Ergebnis({
    required this.titel,
    this.felder = const [],
    this.positionen = const [],
    this.text,
  });

  final String titel;
  final List<(String, String)> felder;
  final List<String> positionen;
  final String? text;

  /// Fertiger Text zum Kopieren oder Speichern.
  String alsText({List<String> preise = const []}) {
    final b = StringBuffer(titel);
    for (final (label, wert) in felder) {
      b.write('\n$label: $wert');
    }
    for (var i = 0; i < positionen.length; i++) {
      b.write('\nPos. ${i + 1}: ${positionen[i]}');
      if (i < preise.length && preise[i].trim().isNotEmpty) {
        b.write(' – ${preise[i].trim()} €');
      }
    }
    if (text != null) b.write('\n\n$text');
    return b.toString();
  }
}

/// Ergebnis der simulierten KI plus Info, ob es ein vorbereitetes Beispiel war.
class KiAntwort {
  const KiAntwort(this.ergebnis, {required this.ausBeispiel});

  final Ergebnis ergebnis;
  final bool ausBeispiel;
}

// ------------------------------------------------------------
// Die drei Assistenten (Texte wie auf der Website)
// ------------------------------------------------------------

const assistenten = <Assistent>[
  Assistent(
    typ: AssistentTyp.angebot,
    titel: 'Angebots-Assistent',
    kurz: 'Aus Stichworten wird ein Angebotstext',
    beschreibung:
        'Nach der Besichtigung kurz einsprechen, was gemacht werden soll. Die KI macht daraus die Leistungen fürs Angebot. Die Preise tragen Sie danach in Ruhe im Angebot ein.',
    icon: Icons.request_quote_outlined,
    farbe: Color(0xFF23406E),
    ergebnisLabel: 'Die KI schreibt',
    beispiele: [
      Beispiel(
        'Bad Krämer',
        'Bad Familie Krämer: alte Fliesen raus, 8 qm Wand neu fliesen, Waschtisch tauschen, Steckdose neben Spiegel.',
        Ergebnis(
          titel: 'Angebot – Bad Familie Krämer',
          positionen: [
            'Demontage und Entsorgung der vorhandenen Wandfliesen',
            'Verlegung neuer Wandfliesen, ca. 8 m²',
            'Austausch des Waschtisches inkl. Anschluss',
            'Installation einer zusätzlichen Steckdose neben dem Spiegel',
          ],
        ),
      ),
      Beispiel(
        'Wohnzimmer Schneider',
        'Wohnzimmer Familie Schneider: vier neue Steckdosen, Deckenleuchte anschließen, alte Leitungen prüfen.',
        Ergebnis(
          titel: 'Angebot – Wohnzimmer Familie Schneider',
          positionen: [
            'Installation von vier zusätzlichen Steckdosen inkl. Leitungsverlegung',
            'Anschluss einer bauseits gestellten Deckenleuchte',
            'Prüfung der vorhandenen Leitungen im Wohnzimmer',
          ],
        ),
      ),
    ],
  ),
  Assistent(
    typ: AssistentTyp.bericht,
    titel: 'Arbeitsbericht-Assistent',
    kurz: 'Sprachnachricht rein, Bericht raus',
    beschreibung:
        'Nach dem Einsatz eine Sprachnachricht – fertig ist der Arbeitsbericht mit Tätigkeiten, Material und Stunden. Die Grundlage für eine schnelle Rechnung.',
    icon: Icons.assignment_turned_in_outlined,
    farbe: Color(0xFF2F7D5B),
    ergebnisLabel: 'Die KI erstellt',
    beispiele: [
      Beispiel(
        'Einsatz Müller',
        'Bei Müller, 2 Stunden, FI-Schalter getauscht, 3 Meter Kabel NYM 3x1,5, Steckdose Küche repariert.',
        Ergebnis(
          titel: 'Arbeitsbericht – Müller',
          felder: [
            ('Kunde', 'Müller'),
            ('Tätigkeiten', 'FI-Schutzschalter getauscht, Steckdose in der Küche instand gesetzt'),
            ('Material', '3 m NYM-J 3x1,5 mm²'),
            ('Arbeitszeit', '2,0 Std.'),
          ],
        ),
      ),
      Beispiel(
        'Gartenhaus Schmidt',
        'Bei Schmidt, 3,5 Stunden, Außensteckdose am Gartenhaus gesetzt, 15 Meter Erdkabel NYY 3x2,5, FI geprüft.',
        Ergebnis(
          titel: 'Arbeitsbericht – Schmidt',
          felder: [
            ('Kunde', 'Schmidt'),
            ('Tätigkeiten', 'Außensteckdose am Gartenhaus installiert, Fehlerstromschutzschalter geprüft'),
            ('Material', '15 m NYY-J 3x2,5 mm²'),
            ('Arbeitszeit', '3,5 Std.'),
          ],
        ),
      ),
    ],
  ),
  Assistent(
    typ: AssistentTyp.email,
    titel: 'E-Mail-Assistent',
    kurz: 'Kurz sagen, was rein soll',
    beschreibung:
        'Sie sagen kurz, was Sie schreiben wollen. Die KI macht daraus eine ordentliche E-Mail an Ihren Kunden.',
    icon: Icons.mail_outline,
    farbe: Color(0xFFC0602F),
    ergebnisLabel: 'Die KI schreibt',
    beispiele: [
      Beispiel(
        'Termin Maier',
        'Herr Maier, Termin Dienstag 8 Uhr passt, Schlüssel fürs Kellerabteil mitbringen.',
        Ergebnis(
          titel: 'E-Mail an Herrn Maier',
          felder: [('Betreff', 'Terminbestätigung Dienstag, 8:00 Uhr')],
          text: 'Sehr geehrter Herr Maier,\n\n'
              'gerne bestätigen wir Ihnen den Termin am Dienstag um 8:00 Uhr. '
              'Bitte halten Sie den Schlüssel für das Kellerabteil bereit.\n\n'
              'Mit freundlichen Grüßen\nIhr Betrieb',
        ),
      ),
      Beispiel(
        'Angebot Krämer',
        'Frau Krämer, Angebot fürs Bad kommt bis Freitag, Fliesen bitte bis Montag aussuchen.',
        Ergebnis(
          titel: 'E-Mail an Frau Krämer',
          felder: [('Betreff', 'Ihr Angebot für die Badsanierung')],
          text: 'Sehr geehrte Frau Krämer,\n\n'
              'Ihr Angebot für die Badsanierung erhalten Sie bis spätestens Freitag. '
              'Damit wir den Zeitplan einhalten können, bitten wir Sie, die Fliesen bis Montag auszuwählen.\n\n'
              'Mit freundlichen Grüßen\nIhr Betrieb',
        ),
      ),
    ],
  ),
];

// ------------------------------------------------------------
// Simulierte KI
// ------------------------------------------------------------

KiAntwort kiErstellen(Assistent a, String eingabe) {
  final t = eingabe.trim();
  for (final b in a.beispiele) {
    if (b.eingabe.trim() == t) return KiAntwort(b.ergebnis, ausBeispiel: true);
  }
  final ergebnis = switch (a.typ) {
    AssistentTyp.angebot => _angebot(t),
    AssistentTyp.bericht => _bericht(t),
    AssistentTyp.email => _email(t),
  };
  return KiAntwort(ergebnis, ausBeispiel: false);
}

List<String> _teile(String s) => s
    .replaceAll(RegExp(r'[„“"]'), '')
    // Komma trennt nur, wenn es nicht zwischen zwei Ziffern steht (1,5 Std.)
    .split(RegExp(r',(?!\d)|(?<!\d),|;|\s+und\s+|\.\s+'))
    .map((t) => t.trim().replaceAll(RegExp(r'\.$'), ''))
    .where((t) => t.isNotEmpty)
    .toList();

String _gross(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

Ergebnis _angebot(String t) {
  var titel = 'Angebot';
  var rest = t;
  final doppelpunkt = t.indexOf(':');
  if (doppelpunkt > 0) {
    titel = 'Angebot – ${t.substring(0, doppelpunkt).trim()}';
    rest = t.substring(doppelpunkt + 1);
  }
  return Ergebnis(titel: titel, positionen: _teile(rest).map(_gross).toList());
}

final _zeitMuster = RegExp(r'(\d+(?:[.,]\d+)?)\s*(?:Std\.?|Stunden?|h)\b', caseSensitive: false);
final _materialMuster = RegExp(r'\d+\s*(?:m|Meter|Stück|Stk\.?)\b', caseSensitive: false);

Ergebnis _bericht(String t) {
  String? kunde;
  String? zeit;
  final material = <String>[];
  final taetigkeiten = <String>[];

  for (final teil in _teile(t)) {
    final zeitTreffer = _zeitMuster.firstMatch(teil);
    if (kunde == null && teil.toLowerCase().startsWith('bei ')) {
      kunde = teil.substring(4).trim();
    } else if (zeit == null && zeitTreffer != null) {
      final zahl = double.tryParse(zeitTreffer.group(1)!.replaceAll(',', '.')) ?? 0;
      zeit = '${zahl.toStringAsFixed(1).replaceAll('.', ',')} Std.';
    } else if (_materialMuster.hasMatch(teil)) {
      material.add(teil);
    } else {
      taetigkeiten.add(_gross(teil));
    }
  }

  return Ergebnis(
    titel: 'Arbeitsbericht${kunde != null ? ' – $kunde' : ''}',
    felder: [
      ('Kunde', kunde ?? '–'),
      ('Tätigkeiten', taetigkeiten.isEmpty ? '–' : taetigkeiten.join(', ')),
      ('Material', material.isEmpty ? '–' : material.join(', ')),
      ('Arbeitszeit', zeit ?? '–'),
    ],
  );
}

final _anredeMuster = RegExp(r'\b(Herr|Frau)\s+([A-ZÄÖÜ][A-Za-zÄÖÜäöüß-]*)');

Ergebnis _email(String t) {
  var anrede = 'Sehr geehrte Damen und Herren,';
  var titel = 'E-Mail';
  var rest = t;
  final treffer = _anredeMuster.firstMatch(t);
  if (treffer != null) {
    final herr = treffer.group(1) == 'Herr';
    final name = treffer.group(2)!;
    anrede = herr ? 'Sehr geehrter Herr $name,' : 'Sehr geehrte Frau $name,';
    titel = herr ? 'E-Mail an Herrn $name' : 'E-Mail an Frau $name';
    rest = t.replaceFirst(treffer.group(0)!, '');
  }
  final saetze = _teile(rest).map((s) => '${_gross(s)}.').join(' ');
  return Ergebnis(
    titel: titel,
    felder: const [('Betreff', 'Ihre Anfrage')],
    text: '$anrede\n\n$saetze\n\nMit freundlichen Grüßen\nIhr Betrieb',
  );
}
