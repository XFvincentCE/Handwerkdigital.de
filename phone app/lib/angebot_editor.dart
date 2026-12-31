import 'package:flutter/material.dart';

import 'betrieb_seite.dart';
import 'daten.dart';
import 'pdf_vorschau.dart';
import 'stil.dart';

/// Angebot für einen Kunden ausarbeiten und als PDF speichern.
class AngebotEditorSeite extends StatefulWidget {
  const AngebotEditorSeite({super.key, required this.angebot, required this.daten});

  final Angebot angebot;
  final AppDaten daten;

  @override
  State<AngebotEditorSeite> createState() => _AngebotEditorSeiteState();
}

class _PosFelder {
  _PosFelder(Position p)
      : beschreibung = TextEditingController(text: p.beschreibung),
        menge = TextEditingController(text: zahl(p.menge)),
        preis = TextEditingController(text: p.einzelpreis == 0 ? '' : _preisText(p.einzelpreis)),
        einheit = einheiten.contains(p.einheit) ? p.einheit : 'psch.';

  final TextEditingController beschreibung;
  final TextEditingController menge;
  final TextEditingController preis;
  String einheit;

  static String _preisText(double w) => w.toStringAsFixed(2).replaceAll('.', ',');

  Position alsPosition() => Position(
        beschreibung: beschreibung.text.trim(),
        menge: zahlLesen(menge.text) ?? 0,
        einheit: einheit,
        einzelpreis: zahlLesen(preis.text) ?? 0,
      );

  void dispose() {
    beschreibung.dispose();
    menge.dispose();
    preis.dispose();
  }
}

class _AngebotEditorSeiteState extends State<AngebotEditorSeite> {
  late final TextEditingController _kunde;
  late final TextEditingController _strasse;
  late final TextEditingController _plzOrt;
  late final TextEditingController _betreff;
  late final TextEditingController _einleitung;
  late final TextEditingController _schluss;
  late final TextEditingController _tage;
  late final List<_PosFelder> _pos;
  bool _speichert = false;

  AppDaten get daten => widget.daten;

  @override
  void initState() {
    super.initState();
    final a = widget.angebot;
    _kunde = TextEditingController(text: a.kundeName);
    _strasse = TextEditingController(text: a.kundeStrasse);
    _plzOrt = TextEditingController(text: a.kundePlzOrt);
    _betreff = TextEditingController(text: a.betreff);
    _einleitung = TextEditingController(text: a.einleitung);
    _schluss = TextEditingController(text: a.schluss);
    _tage = TextEditingController(text: '${a.gueltigTage}');
    _pos = a.positionen.map(_PosFelder.new).toList();
    if (_pos.isEmpty) _pos.add(_PosFelder(Position(beschreibung: '')));
  }

  @override
  void dispose() {
    for (final c in [_kunde, _strasse, _plzOrt, _betreff, _einleitung, _schluss, _tage]) {
      c.dispose();
    }
    for (final p in _pos) {
      p.dispose();
    }
    super.dispose();
  }

  Angebot _aktuell() => Angebot(
        nummer: widget.angebot.nummer,
        datum: widget.angebot.datum,
        gueltigTage: int.tryParse(_tage.text.trim()) ?? 30,
        kundeName: _kunde.text.trim(),
        kundeStrasse: _strasse.text.trim(),
        kundePlzOrt: _plzOrt.text.trim(),
        betreff: _betreff.text.trim(),
        einleitung: _einleitung.text.trim(),
        schluss: _schluss.text.trim(),
        positionen: _pos.map((p) => p.alsPosition()).where((p) => p.beschreibung.isNotEmpty).toList(),
      );

  // Anrede/Schlusstext mitziehen, solange der Nutzer sie nicht selbst geändert hat
  void _kundeGeaendert(String alt, String neu) {
    if (_einleitung.text.trim() == Angebot.standardEinleitung(alt)) {
      _einleitung.text = Angebot.standardEinleitung(neu);
    }
  }

  void _tageGeaendert(String alt, String neu) {
    final a = int.tryParse(alt), n = int.tryParse(neu);
    if (a != null && n != null && _schluss.text.trim() == Angebot.standardSchluss(a)) {
      _schluss.text = Angebot.standardSchluss(n);
    }
  }

  Future<void> _speichern() async {
    final a = _aktuell();
    if (a.kundeName.isEmpty) {
      hinweis(context, 'Bitte den Namen des Kunden eintragen.');
      return;
    }
    if (a.positionen.isEmpty) {
      hinweis(context, 'Bitte mindestens eine Position mit Beschreibung eintragen.');
      return;
    }
    final ohnePreis = a.positionen.where((p) => p.einzelpreis == 0).length;
    if (ohnePreis > 0) {
      final trotzdem = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Preise fehlen noch'),
          content: Text(ohnePreis == a.positionen.length
              ? 'Es sind noch keine Preise eingetragen. Im PDF stünde dann überall 0,00 €.'
              : 'Bei $ohnePreis ${ohnePreis == 1 ? 'Position fehlt' : 'Positionen fehlt'} noch der Preis. '
                  'Im PDF stünde dort 0,00 €.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Preise eintragen')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Trotzdem speichern')),
          ],
        ),
      );
      if (trotzdem != true || !mounted) return;
    }
    setState(() => _speichert = true);
    await daten.angebotSpeichern(a);
    if (!mounted) return;
    hinweis(context, 'Angebot ${a.nummer} gespeichert.');
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => angebotVorschau(a, daten)),
    );
  }

  InputDecoration _deko(String label, {String? hint, String? suffix, IconData? icon}) => InputDecoration(
        labelText: label,
        hintText: hint,
        suffixText: suffix,
        prefixIcon: icon == null ? null : Icon(icon),
        isDense: true,
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
      );

  Widget _abschnitt(String titel, List<Widget> kinder) => Padding(
        padding: const EdgeInsets.only(top: 22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(titel, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
            const SizedBox(height: 10),
            ...kinder,
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final a = _aktuell();
    final b = daten.betrieb;

    return Scaffold(
      appBar: AppBar(title: Text('Angebot ${widget.angebot.nummer}')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
        children: [
          // Hinweis, wenn noch keine eigenen Firmendaten eingetragen sind
          if (!daten.betriebEingerichtet)
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: const Color(0xFFFFF4E5), borderRadius: BorderRadius.circular(14)),
              child: Row(
                children: [
                  const Icon(Icons.info_outline, color: Color(0xFFB26A00)),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text('Ihre Firmendaten fehlen noch. Im PDF steht sonst ein Demo-Briefkopf.',
                        style: TextStyle(fontSize: 13)),
                  ),
                  TextButton(
                    onPressed: () async {
                      await Navigator.of(context)
                          .push(MaterialPageRoute(builder: (_) => BetriebSeite(daten: daten)));
                      if (mounted) setState(() {});
                    },
                    child: const Text('Eintragen'),
                  ),
                ],
              ),
            ),

          _abschnitt('Kunde', [
            TextField(
              controller: _kunde,
              decoration: _deko('Name *', hint: 'z. B. Familie Krämer', icon: Icons.person_outline),
              // a.kundeName ist noch der alte Name (vom letzten Aufbau)
              onChanged: (neu) => setState(() => _kundeGeaendert(a.kundeName, neu.trim())),
            ),
            const SizedBox(height: 10),
            TextField(controller: _strasse, decoration: _deko('Straße und Hausnummer', icon: Icons.place_outlined)),
            const SizedBox(height: 10),
            TextField(controller: _plzOrt, decoration: _deko('PLZ und Ort', icon: Icons.location_city_outlined)),
          ]),

          _abschnitt('Angebot', [
            TextField(
              controller: _betreff,
              decoration: _deko('Betreff / Bauvorhaben', hint: 'z. B. Badsanierung', icon: Icons.title),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _tage,
              keyboardType: TextInputType.number,
              decoration: _deko('Gültig für', suffix: 'Tage', icon: Icons.event_outlined),
              onChanged: (neu) => setState(() => _tageGeaendert('${a.gueltigTage}', neu.trim())),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _einleitung,
              minLines: 3,
              maxLines: 6,
              decoration: _deko('Einleitung'),
            ),
          ]),

          _abschnitt('Positionen', [
            for (var i = 0; i < _pos.length; i++) _positionKarte(i),
            OutlinedButton.icon(
              onPressed: () => setState(() => _pos.add(_PosFelder(Position(beschreibung: '')))),
              icon: const Icon(Icons.add),
              label: const Text('Position hinzufügen'),
            ),
          ]),

          // Summen
          Container(
            margin: const EdgeInsets.only(top: 18),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
            child: Column(
              children: [
                if (!b.kleinunternehmer) ...[
                  _summe('Summe netto', euro(a.netto)),
                  _summe('zzgl. 19 % MwSt.', euro(a.mwst(b))),
                  const Divider(height: 18),
                ],
                _summe('Gesamtbetrag', euro(a.brutto(b)), fett: true),
                if (b.kleinunternehmer)
                  const Padding(
                    padding: EdgeInsets.only(top: 6),
                    child: Text('Ohne MwSt. (Kleinunternehmer, § 19 UStG)',
                        style: TextStyle(color: Colors.black54, fontSize: 12)),
                  ),
              ],
            ),
          ),

          _abschnitt('Schlusstext', [
            TextField(controller: _schluss, minLines: 2, maxLines: 5, decoration: _deko('Schlusstext')),
          ]),

          const SizedBox(height: 22),
          FilledButton.icon(
            onPressed: _speichert ? null : _speichern,
            icon: const Icon(Icons.picture_as_pdf_outlined),
            label: const Text('Als PDF speichern'),
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
          ),
        ],
      ),
    );
  }

  Widget _positionKarte(int i) {
    final p = _pos[i];
    final gesamt = (zahlLesen(p.menge.text) ?? 0) * (zahlLesen(p.preis.text) ?? 0);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(14, 8, 6, 14),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text('Pos. ${i + 1}', style: const TextStyle(fontWeight: FontWeight.w800, color: navy)),
              const Spacer(),
              if (zahlLesen(p.preis.text) == null)
                const Text('Preis offen', style: TextStyle(color: Color(0xFFB26A00), fontWeight: FontWeight.w600))
              else
                Text(euro(gesamt), style: const TextStyle(fontWeight: FontWeight.w700)),
              IconButton(
                tooltip: 'Position löschen',
                icon: const Icon(Icons.delete_outline, size: 20),
                onPressed: _pos.length == 1
                    ? null
                    : () => setState(() {
                          _pos.removeAt(i).dispose();
                        }),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: p.beschreibung,
                  minLines: 1,
                  maxLines: 4,
                  onChanged: (_) => setState(() {}),
                  decoration: _deko('Beschreibung').copyWith(fillColor: hintergrund),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    SizedBox(
                      width: 64,
                      child: TextField(
                        controller: p.menge,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        onChanged: (_) => setState(() {}),
                        decoration: _deko('Menge').copyWith(fillColor: hintergrund),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 106,
                      child: DropdownButtonFormField<String>(
                        initialValue: p.einheit,
                        isExpanded: true,
                        items: [for (final e in einheiten) DropdownMenuItem(value: e, child: Text(e))],
                        onChanged: (e) => setState(() => p.einheit = e ?? p.einheit),
                        decoration: _deko('Einheit').copyWith(fillColor: hintergrund),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: p.preis,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        onChanged: (_) => setState(() {}),
                        decoration: _deko('Einzelpreis', suffix: '€').copyWith(fillColor: hintergrund),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _summe(String label, String wert, {bool fett = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          children: [
            Expanded(
              child: Text(label,
                  style: TextStyle(fontWeight: fett ? FontWeight.w800 : FontWeight.normal, fontSize: fett ? 16 : 14)),
            ),
            Text(wert,
                style: TextStyle(
                    fontWeight: fett ? FontWeight.w800 : FontWeight.w600,
                    fontSize: fett ? 17 : 14,
                    color: fett ? navy : null)),
          ],
        ),
      );
}
