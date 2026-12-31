import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'ki_simulation.dart';

// ------------------------------------------------------------
// Datenmodelle (Betrieb, Angebot, Dokument) und Speicherung.
// Alles wird lokal auf dem Gerät gespeichert (im Browser im
// lokalen Speicher) und übersteht einen Neustart der App.
// ------------------------------------------------------------

// ---------- Formatierung ----------

/// 1234.5 → „1.234,50 €“
String euro(double wert) {
  final negativ = wert < 0;
  final teile = wert.abs().toStringAsFixed(2).split('.');
  final ganz = teile[0].replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => '.');
  return '${negativ ? '-' : ''}$ganz,${teile[1]} €';
}

/// 8.0 → „8“, 8.5 → „8,5“
String zahl(double wert) {
  if (wert == wert.roundToDouble()) return wert.toStringAsFixed(0);
  return wert.toStringAsFixed(2).replaceAll(RegExp(r'0+$'), '').replaceAll('.', ',');
}

/// „1.234,50“ / „8,5“ / „450“ → Zahl (oder null)
double? zahlLesen(String text) {
  var t = text.trim().replaceAll('€', '').replaceAll(' ', '');
  if (t.isEmpty) return null;
  if (t.contains(',')) t = t.replaceAll('.', '').replaceAll(',', '.');
  return double.tryParse(t);
}

/// 08.11.2026
String datumLang(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}';

// ---------- Betrieb (Briefkopf) ----------

class Betrieb {
  const Betrieb({
    this.name = '',
    this.inhaber = '',
    this.strasse = '',
    this.plzOrt = '',
    this.telefon = '',
    this.email = '',
    this.steuernummer = '',
    this.bank = '',
    this.iban = '',
    this.kleinunternehmer = false,
  });

  /// Platzhalter, bis der Nutzer seine eigenen Daten einträgt.
  static const demo = Betrieb(
    name: 'Ihr Betrieb (Demo)',
    inhaber: 'Max Mustermann',
    strasse: 'Musterstraße 12',
    plzOrt: '12345 Musterstadt',
    telefon: '0123 456789',
    email: 'info@example.com',
    steuernummer: '12/345/67890',
    bank: 'Musterbank',
    iban: 'DE00 0000 0000 0000 0000 00',
  );

  final String name;
  final String inhaber;
  final String strasse;
  final String plzOrt;
  final String telefon;
  final String email;
  final String steuernummer;
  final String bank;
  final String iban;

  /// Kleinunternehmer nach § 19 UStG: keine Umsatzsteuer.
  final bool kleinunternehmer;

  Map<String, dynamic> toJson() => {
        'name': name,
        'inhaber': inhaber,
        'strasse': strasse,
        'plzOrt': plzOrt,
        'telefon': telefon,
        'email': email,
        'steuernummer': steuernummer,
        'bank': bank,
        'iban': iban,
        'kleinunternehmer': kleinunternehmer,
      };

  factory Betrieb.fromJson(Map<String, dynamic> j) => Betrieb(
        name: j['name'] ?? '',
        inhaber: j['inhaber'] ?? '',
        strasse: j['strasse'] ?? '',
        plzOrt: j['plzOrt'] ?? '',
        telefon: j['telefon'] ?? '',
        email: j['email'] ?? '',
        steuernummer: j['steuernummer'] ?? '',
        bank: j['bank'] ?? '',
        iban: j['iban'] ?? '',
        kleinunternehmer: j['kleinunternehmer'] ?? false,
      );
}

// ---------- Angebot ----------

const einheiten = ['psch.', 'Stk.', 'Std.', 'm', 'm²', 'm³', 'kg', 'l'];
const mwstSatz = 0.19;

class Position {
  Position({
    required this.beschreibung,
    this.menge = 1,
    this.einheit = 'psch.',
    this.einzelpreis = 0,
  });

  String beschreibung;
  double menge;
  String einheit;
  double einzelpreis;

  double get gesamt => menge * einzelpreis;

  Map<String, dynamic> toJson() => {
        'beschreibung': beschreibung,
        'menge': menge,
        'einheit': einheit,
        'einzelpreis': einzelpreis,
      };

  factory Position.fromJson(Map<String, dynamic> j) => Position(
        beschreibung: j['beschreibung'] ?? '',
        menge: (j['menge'] as num?)?.toDouble() ?? 1,
        einheit: j['einheit'] ?? 'psch.',
        einzelpreis: (j['einzelpreis'] as num?)?.toDouble() ?? 0,
      );
}

class Angebot {
  Angebot({
    required this.nummer,
    required this.datum,
    this.gueltigTage = 30,
    this.kundeName = '',
    this.kundeStrasse = '',
    this.kundePlzOrt = '',
    this.betreff = '',
    this.einleitung = '',
    this.schluss = '',
    List<Position>? positionen,
  }) : positionen = positionen ?? [];

  String nummer;
  DateTime datum;
  int gueltigTage;
  String kundeName;
  String kundeStrasse;
  String kundePlzOrt;
  String betreff;
  String einleitung;
  String schluss;
  List<Position> positionen;

  DateTime get gueltigBis => datum.add(Duration(days: gueltigTage));
  double get netto => positionen.fold(0.0, (s, p) => s + p.gesamt);
  double mwst(Betrieb b) => b.kleinunternehmer ? 0 : netto * mwstSatz;
  double brutto(Betrieb b) => netto + mwst(b);

  static String anredeFuer(String kunde) {
    final k = kunde.trim();
    if (k.startsWith('Familie ')) return 'Sehr geehrte $k,';
    if (k.startsWith('Herr ')) return 'Sehr geehrter $k,';
    if (k.startsWith('Frau ')) return 'Sehr geehrte $k,';
    return 'Sehr geehrte Damen und Herren,';
  }

  static String standardEinleitung(String kunde) =>
      '${anredeFuer(kunde)}\n\nvielen Dank für Ihre Anfrage. Gerne bieten wir Ihnen die folgenden Leistungen an:';

  static String standardSchluss(int tage) =>
      'Dieses Angebot ist $tage Tage gültig. Über Ihren Auftrag würden wir uns sehr freuen. '
      'Bei Fragen sind wir jederzeit gerne für Sie da.';

  /// Erstellt ein Angebot aus dem Ergebnis des Angebots-Assistenten.
  /// Preise trägt der Handwerker erst im Angebot ein.
  factory Angebot.ausKi(Ergebnis e, {required String nummer}) {
    // Titel „Angebot – Bad Familie Krämer“ → Betreff „Bad“, Kunde „Familie Krämer“
    var rest = e.titel.replaceFirst(RegExp(r'^Angebot\s*[–-]?\s*'), '').trim();
    var kunde = '';
    final k = RegExp(r'(Familie|Herr|Frau)\s+[A-ZÄÖÜ][A-Za-zÄÖÜäöüß-]*').firstMatch(rest);
    if (k != null) {
      kunde = k.group(0)!;
      rest = rest.replaceFirst(kunde, '').trim();
    }

    final positionen = e.positionen.map(_positionAusText).toList();

    return Angebot(
      nummer: nummer,
      datum: DateTime.now(),
      kundeName: kunde,
      betreff: rest,
      einleitung: standardEinleitung(kunde),
      schluss: standardSchluss(30),
      positionen: positionen,
    );
  }

  static const _zahlwoerter = {
    'zwei': 2, 'drei': 3, 'vier': 4, 'fünf': 5, 'sechs': 6,
    'sieben': 7, 'acht': 8, 'neun': 9, 'zehn': 10, 'zwölf': 12,
  };

  /// Menge und Einheit aus dem Text lesen, z. B. „ca. 8 m²“ oder „vier … Steckdosen“.
  static Position _positionAusText(String text) {
    final mitEinheit = RegExp(
      // Kein \b am Ende: nach „²“/„³“ greift die Wortgrenze nicht
      r'(?:ca\.?\s*)?(\d+(?:[.,]\d+)?)\s*(m²|qm|m³|lfm|m|Stk\.?|Stück|Std\.?|Stunden|kg|l)(?![A-Za-zÄÖÜäöüß])',
      caseSensitive: false,
    ).firstMatch(text);
    if (mitEinheit != null) {
      final menge = zahlLesen(mitEinheit.group(1)!) ?? 1;
      final roh = mitEinheit.group(2)!.toLowerCase();
      final einheit = switch (roh) {
        'qm' || 'm²' => 'm²',
        'm³' => 'm³',
        'lfm' || 'm' => 'm',
        'std' || 'std.' || 'stunden' => 'Std.',
        'kg' => 'kg',
        'l' => 'l',
        _ => 'Stk.',
      };
      return Position(beschreibung: text, menge: menge, einheit: einheit);
    }
    for (final MapEntry(key: wort, value: anzahl) in _zahlwoerter.entries) {
      if (RegExp('\\b$wort\\b', caseSensitive: false).hasMatch(text)) {
        return Position(beschreibung: text, menge: anzahl.toDouble(), einheit: 'Stk.');
      }
    }
    return Position(beschreibung: text);
  }

  Map<String, dynamic> toJson() => {
        'nummer': nummer,
        'datum': datum.toIso8601String(),
        'gueltigTage': gueltigTage,
        'kundeName': kundeName,
        'kundeStrasse': kundeStrasse,
        'kundePlzOrt': kundePlzOrt,
        'betreff': betreff,
        'einleitung': einleitung,
        'schluss': schluss,
        'positionen': positionen.map((p) => p.toJson()).toList(),
      };

  factory Angebot.fromJson(Map<String, dynamic> j) => Angebot(
        nummer: j['nummer'] ?? '',
        datum: DateTime.tryParse(j['datum'] ?? '') ?? DateTime.now(),
        gueltigTage: j['gueltigTage'] ?? 30,
        kundeName: j['kundeName'] ?? '',
        kundeStrasse: j['kundeStrasse'] ?? '',
        kundePlzOrt: j['kundePlzOrt'] ?? '',
        betreff: j['betreff'] ?? '',
        einleitung: j['einleitung'] ?? '',
        schluss: j['schluss'] ?? '',
        positionen: ((j['positionen'] as List?) ?? [])
            .map((p) => Position.fromJson(Map<String, dynamic>.from(p)))
            .toList(),
      );
}

// ---------- Arbeitsbericht (mit Unterschrift des Kunden) ----------

class Arbeitsbericht {
  Arbeitsbericht({
    required this.nummer,
    required this.datum,
    this.kundeName = '',
    this.kundeStrasse = '',
    this.kundePlzOrt = '',
    this.einsatzort = '',
    this.taetigkeiten = '',
    List<String>? material,
    this.stunden = 0,
    this.bemerkung = '',
    this.unterschrift,
    this.unterschriftName = '',
    this.unterschriftZeit,
  }) : material = material ?? [];

  String nummer;
  DateTime datum;
  String kundeName;
  String kundeStrasse;
  String kundePlzOrt;
  String einsatzort;
  String taetigkeiten;
  List<String> material;
  double stunden;
  String bemerkung;

  /// Unterschrift des Kunden als PNG-Bild (null = noch nicht unterschrieben).
  Uint8List? unterschrift;
  String unterschriftName;
  DateTime? unterschriftZeit;

  bool get unterschrieben => unterschrift != null && unterschrift!.isNotEmpty;

  /// Erstellt einen Bericht aus dem Ergebnis des Arbeitsbericht-Assistenten.
  factory Arbeitsbericht.ausKi(Ergebnis e, {required String nummer}) {
    String feld(String name) {
      for (final (label, wert) in e.felder) {
        if (label == name) return wert == '–' ? '' : wert;
      }
      return '';
    }

    return Arbeitsbericht(
      nummer: nummer,
      datum: DateTime.now(),
      kundeName: feld('Kunde'),
      // Tätigkeiten untereinander, Material als Liste
      taetigkeiten: feld('Tätigkeiten').split(', ').where((t) => t.trim().isNotEmpty).join('\n'),
      material: feld('Material').split(', ').where((t) => t.trim().isNotEmpty).toList(),
      stunden: zahlLesen(feld('Arbeitszeit').replaceAll('Std.', '')) ?? 0,
    );
  }

  Map<String, dynamic> toJson() => {
        'nummer': nummer,
        'datum': datum.toIso8601String(),
        'kundeName': kundeName,
        'kundeStrasse': kundeStrasse,
        'kundePlzOrt': kundePlzOrt,
        'einsatzort': einsatzort,
        'taetigkeiten': taetigkeiten,
        'material': material,
        'stunden': stunden,
        'bemerkung': bemerkung,
        'unterschrift': unterschrift == null ? null : base64Encode(unterschrift!),
        'unterschriftName': unterschriftName,
        'unterschriftZeit': unterschriftZeit?.toIso8601String(),
      };

  factory Arbeitsbericht.fromJson(Map<String, dynamic> j) => Arbeitsbericht(
        nummer: j['nummer'] ?? '',
        datum: DateTime.tryParse(j['datum'] ?? '') ?? DateTime.now(),
        kundeName: j['kundeName'] ?? '',
        kundeStrasse: j['kundeStrasse'] ?? '',
        kundePlzOrt: j['kundePlzOrt'] ?? '',
        einsatzort: j['einsatzort'] ?? '',
        taetigkeiten: j['taetigkeiten'] ?? '',
        material: ((j['material'] as List?) ?? []).map((m) => '$m').toList(),
        stunden: (j['stunden'] as num?)?.toDouble() ?? 0,
        bemerkung: j['bemerkung'] ?? '',
        unterschrift: j['unterschrift'] == null ? null : base64Decode(j['unterschrift']),
        unterschriftName: j['unterschriftName'] ?? '',
        unterschriftZeit: DateTime.tryParse(j['unterschriftZeit'] ?? ''),
      );
}

// ---------- Text-Dokumente (E-Mail …) ----------

class Dokument {
  Dokument({required this.typ, required this.titel, required this.text, DateTime? zeit})
      : zeit = zeit ?? DateTime.now();

  final AssistentTyp typ;
  final String titel;
  final String text;
  final DateTime zeit;

  Map<String, dynamic> toJson() =>
      {'typ': typ.name, 'titel': titel, 'text': text, 'zeit': zeit.toIso8601String()};

  factory Dokument.fromJson(Map<String, dynamic> j) => Dokument(
        typ: AssistentTyp.values.firstWhere((t) => t.name == j['typ'],
            orElse: () => AssistentTyp.bericht),
        titel: j['titel'] ?? '',
        text: j['text'] ?? '',
        zeit: DateTime.tryParse(j['zeit'] ?? ''),
      );
}

// ---------- App-Daten mit Speicherung ----------

class AppDaten extends ChangeNotifier {
  AppDaten._(this._prefs);

  final SharedPreferences _prefs;
  Betrieb betrieb = Betrieb.demo;
  bool betriebEingerichtet = false;
  final List<Angebot> angebote = [];
  final List<Arbeitsbericht> berichte = [];
  final List<Dokument> dokumente = [];
  int _zaehler = 0;
  int _berichtZaehler = 0;

  static const _kBetrieb = 'betrieb';
  static const _kAngebote = 'angebote';
  static const _kBerichte = 'berichte';
  static const _kDokumente = 'dokumente';
  static const _kZaehler = 'angebotZaehler';
  static const _kBerichtZaehler = 'berichtZaehler';

  static Future<AppDaten> laden() async {
    final d = AppDaten._(await SharedPreferences.getInstance());
    d._einlesen();
    return d;
  }

  void _einlesen() {
    try {
      final b = _prefs.getString(_kBetrieb);
      if (b != null) {
        betrieb = Betrieb.fromJson(jsonDecode(b));
        betriebEingerichtet = true;
      }
      final a = _prefs.getString(_kAngebote);
      if (a != null) {
        angebote.addAll((jsonDecode(a) as List).map((e) => Angebot.fromJson(Map<String, dynamic>.from(e))));
      }
      final r = _prefs.getString(_kBerichte);
      if (r != null) {
        berichte.addAll((jsonDecode(r) as List).map((e) => Arbeitsbericht.fromJson(Map<String, dynamic>.from(e))));
      }
      final t = _prefs.getString(_kDokumente);
      if (t != null) {
        dokumente.addAll((jsonDecode(t) as List).map((e) => Dokument.fromJson(Map<String, dynamic>.from(e))));
      }
      _zaehler = _prefs.getInt(_kZaehler) ?? angebote.length;
      _berichtZaehler = _prefs.getInt(_kBerichtZaehler) ?? berichte.length;
    } catch (e) {
      debugPrint('Gespeicherte Daten konnten nicht gelesen werden: $e');
    }
  }

  int get anzahlDokumente => angebote.length + berichte.length + dokumente.length;

  String naechsteNummer() =>
      'AN-${DateTime.now().year}-${(_zaehler + 1).toString().padLeft(3, '0')}';

  String naechsteBerichtNummer() =>
      'AB-${DateTime.now().year}-${(_berichtZaehler + 1).toString().padLeft(3, '0')}';

  Future<void> berichtSpeichern(Arbeitsbericht b) async {
    final i = berichte.indexWhere((x) => x.nummer == b.nummer);
    if (i >= 0) {
      berichte[i] = b;
    } else {
      berichte.insert(0, b);
      _berichtZaehler++;
      await _prefs.setInt(_kBerichtZaehler, _berichtZaehler);
    }
    await _berichteSchreiben();
  }

  Future<void> berichtLoeschen(Arbeitsbericht b) async {
    berichte.removeWhere((x) => x.nummer == b.nummer);
    await _berichteSchreiben();
  }

  Future<void> _berichteSchreiben() async {
    await _prefs.setString(_kBerichte, jsonEncode(berichte.map((b) => b.toJson()).toList()));
    notifyListeners();
  }

  Future<void> betriebSpeichern(Betrieb b) async {
    betrieb = b;
    betriebEingerichtet = true;
    await _prefs.setString(_kBetrieb, jsonEncode(b.toJson()));
    notifyListeners();
  }

  Future<void> angebotSpeichern(Angebot a) async {
    final i = angebote.indexWhere((x) => x.nummer == a.nummer);
    if (i >= 0) {
      angebote[i] = a;
    } else {
      angebote.insert(0, a);
      _zaehler++;
      await _prefs.setInt(_kZaehler, _zaehler);
    }
    await _angeboteSchreiben();
  }

  Future<void> angebotLoeschen(Angebot a) async {
    angebote.removeWhere((x) => x.nummer == a.nummer);
    await _angeboteSchreiben();
  }

  Future<void> dokumentSpeichern(Dokument d) async {
    dokumente.insert(0, d);
    await _dokumenteSchreiben();
  }

  Future<void> dokumentLoeschen(Dokument d) async {
    dokumente.remove(d);
    await _dokumenteSchreiben();
  }

  Future<void> _angeboteSchreiben() async {
    await _prefs.setString(_kAngebote, jsonEncode(angebote.map((a) => a.toJson()).toList()));
    notifyListeners();
  }

  Future<void> _dokumenteSchreiben() async {
    await _prefs.setString(_kDokumente, jsonEncode(dokumente.map((d) => d.toJson()).toList()));
    notifyListeners();
  }
}
