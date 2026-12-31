import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'betrieb_seite.dart';
import 'bericht_pdf.dart';
import 'daten.dart';
import 'pdf_vorschau.dart';
import 'stil.dart';
import 'unterschrift_feld.dart';

/// Arbeitsbericht ausfüllen, vom Kunden unterschreiben lassen und als PDF speichern.
class BerichtEditorSeite extends StatefulWidget {
  const BerichtEditorSeite({super.key, required this.bericht, required this.daten});

  final Arbeitsbericht bericht;
  final AppDaten daten;

  @override
  State<BerichtEditorSeite> createState() => _BerichtEditorSeiteState();
}

class _BerichtEditorSeiteState extends State<BerichtEditorSeite> {
  late final TextEditingController _kunde;
  late final TextEditingController _strasse;
  late final TextEditingController _plzOrt;
  late final TextEditingController _einsatzort;
  late final TextEditingController _taetigkeiten;
  late final TextEditingController _material;
  late final TextEditingController _stunden;
  late final TextEditingController _bemerkung;
  late final TextEditingController _unterzeichner;
  final _unterschrift = UnterschriftController();
  late DateTime _datum;
  Uint8List? _vorhandeneUnterschrift; // beim Bearbeiten eines unterschriebenen Berichts
  bool _speichert = false;

  AppDaten get daten => widget.daten;

  @override
  void initState() {
    super.initState();
    final r = widget.bericht;
    _kunde = TextEditingController(text: r.kundeName);
    _strasse = TextEditingController(text: r.kundeStrasse);
    _plzOrt = TextEditingController(text: r.kundePlzOrt);
    _einsatzort = TextEditingController(text: r.einsatzort);
    _taetigkeiten = TextEditingController(text: r.taetigkeiten);
    _material = TextEditingController(text: r.material.join('\n'));
    _stunden = TextEditingController(text: r.stunden == 0 ? '' : zahl(r.stunden));
    _bemerkung = TextEditingController(text: r.bemerkung);
    _unterzeichner = TextEditingController(text: r.unterschriftName);
    _datum = r.datum;
    _vorhandeneUnterschrift = r.unterschrift;
    _unterschrift.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    for (final c in [_kunde, _strasse, _plzOrt, _einsatzort, _taetigkeiten, _material, _stunden, _bemerkung, _unterzeichner]) {
      c.dispose();
    }
    _unterschrift.dispose();
    super.dispose();
  }

  double get _stundenWert => zahlLesen(_stunden.text) ?? 0;

  void _stundenAendern(double delta) {
    final neu = (_stundenWert + delta).clamp(0, 99).toDouble();
    setState(() => _stunden.text = neu == 0 ? '' : zahl(neu));
  }

  Future<void> _datumWaehlen() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _datum,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
      locale: const Locale('de'),
    );
    if (d != null) setState(() => _datum = d);
  }

  Future<void> _speichern() async {
    if (_kunde.text.trim().isEmpty) {
      hinweis(context, 'Bitte den Namen des Kunden eintragen.');
      return;
    }
    if (_taetigkeiten.text.trim().isEmpty) {
      hinweis(context, 'Bitte mindestens eine ausgeführte Tätigkeit eintragen.');
      return;
    }

    final neueUnterschrift = await _unterschrift.alsPng();
    final unterschrift = neueUnterschrift ?? _vorhandeneUnterschrift;
    if (!mounted) return;

    if (unterschrift == null) {
      final trotzdem = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Noch keine Unterschrift'),
          content: const Text(
              'Der Kunde hat noch nicht unterschrieben. Sie können den Bericht trotzdem speichern '
              'und ausgedruckt unterschreiben lassen.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Unterschreiben lassen')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Ohne speichern')),
          ],
        ),
      );
      if (trotzdem != true || !mounted) return;
    }

    final r = Arbeitsbericht(
      nummer: widget.bericht.nummer,
      datum: _datum,
      kundeName: _kunde.text.trim(),
      kundeStrasse: _strasse.text.trim(),
      kundePlzOrt: _plzOrt.text.trim(),
      einsatzort: _einsatzort.text.trim(),
      taetigkeiten: _taetigkeiten.text.trim(),
      material: _material.text.split('\n').map((m) => m.trim()).where((m) => m.isNotEmpty).toList(),
      stunden: _stundenWert,
      bemerkung: _bemerkung.text.trim(),
      unterschrift: unterschrift,
      unterschriftName: _unterzeichner.text.trim(),
      unterschriftZeit: neueUnterschrift != null ? DateTime.now() : widget.bericht.unterschriftZeit,
    );

    setState(() => _speichert = true);
    await daten.berichtSpeichern(r);
    if (!mounted) return;
    hinweis(context, 'Arbeitsbericht ${r.nummer} gespeichert.');
    Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => berichtVorschau(r, daten)));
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

  Widget _abschnitt(String titel, List<Widget> kinder, {String? info}) => Padding(
        padding: const EdgeInsets.only(top: 22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(titel, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
            if (info != null) Text(info, style: const TextStyle(color: Colors.black54, fontSize: 13)),
            const SizedBox(height: 10),
            ...kinder,
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Bericht ${widget.bericht.nummer}')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
        children: [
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
            TextField(controller: _kunde, decoration: _deko('Name *', hint: 'z. B. Familie Müller', icon: Icons.person_outline)),
            const SizedBox(height: 10),
            TextField(controller: _strasse, decoration: _deko('Straße und Hausnummer', icon: Icons.place_outlined)),
            const SizedBox(height: 10),
            TextField(controller: _plzOrt, decoration: _deko('PLZ und Ort', icon: Icons.location_city_outlined)),
          ]),

          _abschnitt('Einsatz', [
            InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: _datumWaehlen,
              child: InputDecorator(
                decoration: _deko('Datum', icon: Icons.event_outlined),
                child: Text(datumLang(_datum)),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _einsatzort,
              decoration: _deko('Einsatzort (falls abweichend)', hint: 'z. B. Gartenhaus, 1. OG', icon: Icons.home_work_outlined),
            ),
          ]),

          _abschnitt('Ausgeführte Arbeiten', info: 'Eine Tätigkeit pro Zeile', [
            TextField(controller: _taetigkeiten, minLines: 3, maxLines: 8, decoration: _deko('Tätigkeiten *')),
          ]),

          _abschnitt('Material', info: 'Ein Material pro Zeile', [
            TextField(
              controller: _material,
              minLines: 2,
              maxLines: 8,
              decoration: _deko('Verwendetes Material', hint: 'z. B. 3 m NYM-J 3x1,5 mm²'),
            ),
          ]),

          _abschnitt('Arbeitszeit', [
            Row(
              children: [
                IconButton.filledTonal(
                  tooltip: 'Eine halbe Stunde weniger',
                  onPressed: () => _stundenAendern(-0.5),
                  icon: const Icon(Icons.remove),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _stunden,
                    textAlign: TextAlign.center,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    onChanged: (_) => setState(() {}),
                    decoration: _deko('Stunden', suffix: 'Std.'),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filledTonal(
                  tooltip: 'Eine halbe Stunde mehr',
                  onPressed: () => _stundenAendern(0.5),
                  icon: const Icon(Icons.add),
                ),
              ],
            ),
          ]),

          _abschnitt('Bemerkung', [
            TextField(
              controller: _bemerkung,
              minLines: 2,
              maxLines: 5,
              decoration: _deko('Bemerkung (optional)', hint: 'z. B. Restarbeiten, Hinweise für den Kunden'),
            ),
          ]),

          _abschnitt('Unterschrift des Kunden',
              info: 'Der Kunde bestätigt, dass die Arbeiten ausgeführt wurden.', [
            if (_vorhandeneUnterschrift != null && _unterschrift.leer) ...[
              Container(
                height: 120,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
                child: Image.memory(_vorhandeneUnterschrift!, fit: BoxFit.contain),
              ),
              TextButton.icon(
                onPressed: () => setState(() => _vorhandeneUnterschrift = null),
                icon: const Icon(Icons.refresh),
                label: const Text('Neu unterschreiben lassen'),
              ),
            ] else ...[
              UnterschriftFeld(controller: _unterschrift),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: _unterschrift.leer ? null : _unterschrift.loeschen,
                  icon: const Icon(Icons.backspace_outlined, size: 18),
                  label: const Text('Unterschrift löschen'),
                ),
              ),
            ],
            TextField(
              controller: _unterzeichner,
              decoration: _deko('Name des Unterzeichners', hint: 'z. B. Herr Müller', icon: Icons.draw_outlined),
            ),
          ]),

          const SizedBox(height: 22),
          FilledButton.icon(
            onPressed: _speichert ? null : _speichern,
            icon: const Icon(Icons.picture_as_pdf_outlined),
            label: const Text('Als PDF speichern'),
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
          ),
          const SizedBox(height: 6),
          Text('Arbeitszeit: ${stundenText(_stundenWert)}',
              textAlign: TextAlign.center, style: const TextStyle(color: Colors.black45, fontSize: 12)),
        ],
      ),
    );
  }
}
