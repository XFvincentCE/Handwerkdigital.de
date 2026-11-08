import 'package:flutter/material.dart';

import 'daten.dart';
import 'stil.dart';

/// „Mein Betrieb“: Firmendaten für den Briefkopf der Angebote.
class BetriebSeite extends StatefulWidget {
  const BetriebSeite({super.key, required this.daten});

  final AppDaten daten;

  @override
  State<BetriebSeite> createState() => _BetriebSeiteState();
}

class _BetriebSeiteState extends State<BetriebSeite> {
  late final Map<String, TextEditingController> _f;
  late bool _klein;

  @override
  void initState() {
    super.initState();
    final b = widget.daten.betriebEingerichtet ? widget.daten.betrieb : const Betrieb();
    _f = {
      'name': TextEditingController(text: b.name),
      'inhaber': TextEditingController(text: b.inhaber),
      'strasse': TextEditingController(text: b.strasse),
      'plzOrt': TextEditingController(text: b.plzOrt),
      'telefon': TextEditingController(text: b.telefon),
      'email': TextEditingController(text: b.email),
      'steuernummer': TextEditingController(text: b.steuernummer),
      'bank': TextEditingController(text: b.bank),
      'iban': TextEditingController(text: b.iban),
    };
    _klein = b.kleinunternehmer;
  }

  @override
  void dispose() {
    for (final c in _f.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _speichern() async {
    if (_f['name']!.text.trim().isEmpty) {
      hinweis(context, 'Bitte mindestens den Namen des Betriebs eintragen.');
      return;
    }
    await widget.daten.betriebSpeichern(Betrieb(
      name: _f['name']!.text.trim(),
      inhaber: _f['inhaber']!.text.trim(),
      strasse: _f['strasse']!.text.trim(),
      plzOrt: _f['plzOrt']!.text.trim(),
      telefon: _f['telefon']!.text.trim(),
      email: _f['email']!.text.trim(),
      steuernummer: _f['steuernummer']!.text.trim(),
      bank: _f['bank']!.text.trim(),
      iban: _f['iban']!.text.trim(),
      kleinunternehmer: _klein,
    ));
    if (!mounted) return;
    hinweis(context, 'Betriebsdaten gespeichert.');
    Navigator.of(context).pop();
  }

  Widget _feld(String key, String label, {IconData? icon, TextInputType? typ, String? hint}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: _f[key],
        keyboardType: typ,
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          prefixIcon: icon == null ? null : Icon(icon),
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Mein Betrieb')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          const Text('Diese Angaben erscheinen im Briefkopf und in der Fußzeile Ihrer Angebote.',
              style: TextStyle(color: Colors.black54)),
          const SizedBox(height: 16),
          _feld('name', 'Name des Betriebs *', icon: Icons.storefront_outlined, hint: 'z. B. Elektro Müller GmbH'),
          _feld('inhaber', 'Inhaber / Ansprechpartner', icon: Icons.person_outline),
          _feld('strasse', 'Straße und Hausnummer', icon: Icons.place_outlined),
          _feld('plzOrt', 'PLZ und Ort', icon: Icons.location_city_outlined),
          _feld('telefon', 'Telefon', icon: Icons.phone_outlined, typ: TextInputType.phone),
          _feld('email', 'E-Mail', icon: Icons.mail_outline, typ: TextInputType.emailAddress),
          const SizedBox(height: 8),
          const Text('Für die Fußzeile', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 10),
          _feld('steuernummer', 'Steuernummer oder USt-IdNr.', icon: Icons.receipt_long_outlined),
          _feld('bank', 'Bank', icon: Icons.account_balance_outlined),
          _feld('iban', 'IBAN', icon: Icons.credit_card_outlined),
          Container(
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
            child: SwitchListTile(
              value: _klein,
              onChanged: (v) => setState(() => _klein = v),
              title: const Text('Kleinunternehmer (§ 19 UStG)'),
              subtitle: const Text('Angebote ohne Mehrwertsteuer'),
            ),
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: _speichern,
            icon: const Icon(Icons.check),
            label: const Text('Speichern'),
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          ),
        ],
      ),
    );
  }
}
