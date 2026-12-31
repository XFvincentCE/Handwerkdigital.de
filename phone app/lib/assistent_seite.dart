import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'package:url_launcher/url_launcher.dart';

import 'angebot_editor.dart';
import 'bericht_editor.dart';
import 'daten.dart';
import 'ki_simulation.dart';
import 'mail_versand.dart';
import 'stil.dart';

/// mailto-Link mit Empfänger, Betreff und Text (Umlaute/Zeilenumbrüche korrekt kodiert).
Uri mailtoUri({String an = '', required String betreff, required String text}) => Uri.parse(
      'mailto:${Uri.encodeComponent(an)}'
      '?subject=${Uri.encodeComponent(betreff)}'
      '&body=${Uri.encodeComponent(text)}',
    );

/// Neue E-Mail in Gmail (Browser), bereits ausgefüllt.
Uri gmailUri({String an = '', required String betreff, required String text}) =>
    Uri.https('mail.google.com', '/mail/', {'view': 'cm', 'fs': '1', 'to': an, 'su': betreff, 'body': text});

/// Neue E-Mail in Outlook (Browser), bereits ausgefüllt.
Uri outlookUri({String an = '', required String betreff, required String text}) =>
    Uri.https('outlook.live.com', '/mail/0/deeplink/compose', {'to': an, 'subject': betreff, 'body': text});

/// Bildschirm eines Assistenten: einsprechen/eintippen → KI erstellt → prüfen.
class AssistentSeite extends StatefulWidget {
  const AssistentSeite({super.key, required this.assistent, required this.daten});

  final Assistent assistent;
  final AppDaten daten;

  @override
  State<AssistentSeite> createState() => _AssistentSeiteState();
}

class _AssistentSeiteState extends State<AssistentSeite> {
  final _eingabe = TextEditingController();
  final _empfaenger = TextEditingController();
  final _empfaengerFokus = FocusNode();
  final _fokus = FocusNode();
  final _scroll = ScrollController();
  final _sprache = SpeechToText();
  int _beispiel = 0;
  bool _aufnahme = false;
  bool _spracheBereit = false;
  String? _sprachId;
  String _textVorAufnahme = '';
  bool _laedt = false;
  KiAntwort? _antwort;

  Assistent get a => widget.assistent;

  @override
  void initState() {
    super.initState();
    _eingabe.text = a.beispiele.first.eingabe;
  }

  @override
  void dispose() {
    if (_aufnahme) _sprache.cancel();
    _eingabe.dispose();
    _empfaenger.dispose();
    _empfaengerFokus.dispose();
    _fokus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _beispielWaehlen(int i) {
    setState(() {
      _beispiel = i;
      _eingabe.text = a.beispiele[i].eingabe;
      _antwort = null;
    });
  }

  bool get _istBeispieltext => a.beispiele.any((b) => b.eingabe == _eingabe.text);

  // ----------------------------------------------------------
  // Sprachaufnahme (Spracherkennung des Handys bzw. von Chrome)
  // ----------------------------------------------------------

  Future<bool> _spracheVorbereiten() async {
    if (_spracheBereit) return true;
    try {
      _spracheBereit = await _sprache.initialize(
        onStatus: (status) {
          if ((status == 'done' || status == 'notListening') && mounted && _aufnahme) {
            setState(() => _aufnahme = false);
          }
        },
        onError: (fehler) {
          if (!mounted) return;
          setState(() => _aufnahme = false);
          hinweis(context, _fehlerText(fehler.errorMsg));
        },
      );
    } catch (_) {
      _spracheBereit = false;
    }
    if (!_spracheBereit) return false;

    // Deutsche Spracherkennung wählen, falls vorhanden
    try {
      final sprachen = await _sprache.locales();
      final deutsch = sprachen.where((l) => l.localeId.toLowerCase().startsWith('de'));
      _sprachId = deutsch.isNotEmpty ? deutsch.first.localeId : (kIsWeb ? 'de-DE' : null);
    } catch (_) {
      _sprachId = kIsWeb ? 'de-DE' : null;
    }
    return true;
  }

  String _fehlerText(String code) {
    final c = code.toLowerCase();
    if (c.contains('permission') || c.contains('not-allowed') || c.contains('not_allowed')) {
      return 'Kein Zugriff aufs Mikrofon. Bitte erlauben Sie den Zugriff in den Einstellungen.';
    }
    if (c.contains('no_match') || c.contains('no-speech') || c.contains('timeout')) {
      return 'Nichts verstanden – bitte noch einmal deutlich sprechen.';
    }
    if (c.contains('network')) {
      return 'Die Spracherkennung braucht eine Internetverbindung.';
    }
    return 'Die Spracherkennung hat nicht geklappt ($code). Sie können den Text auch eintippen.';
  }

  Future<void> _aufnahmeUmschalten() async {
    if (_aufnahme) {
      await _sprache.stop();
      if (mounted) setState(() => _aufnahme = false);
      return;
    }

    FocusScope.of(context).unfocus();
    final bereit = await _spracheVorbereiten();
    if (!mounted) return;
    if (!bereit) {
      hinweis(context, 'Spracherkennung ist hier nicht verfügbar. Bitte tippen Sie den Text ein.');
      _fokus.requestFocus();
      return;
    }

    // Unveränderte Beispieltexte werden ersetzt, eigener Text wird ergänzt.
    _textVorAufnahme = _istBeispieltext ? '' : _eingabe.text.trim();
    setState(() {
      _aufnahme = true;
      _antwort = null;
      _eingabe.text = _textVorAufnahme;
    });

    await _sprache.listen(
      onResult: (ergebnis) {
        if (!mounted) return;
        setState(() {
          _eingabe.text = [_textVorAufnahme, ergebnis.recognizedWords]
              .where((t) => t.isNotEmpty)
              .join(' ');
          _eingabe.selection = TextSelection.collapsed(offset: _eingabe.text.length);
        });
      },
      listenOptions: SpeechListenOptions(
        localeId: _sprachId,
        partialResults: true,
        cancelOnError: true,
        listenFor: const Duration(minutes: 2),
        pauseFor: const Duration(seconds: 5),
      ),
    );
  }

  Future<void> _erstellen() async {
    if (_eingabe.text.trim().isEmpty) {
      hinweis(context, 'Bitte zuerst etwas einsprechen oder eintippen.');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => _laedt = true);
    await Future.delayed(const Duration(milliseconds: 1400));
    if (!mounted) return;

    final antwort = kiErstellen(a, _eingabe.text);
    setState(() {
      _laedt = false;
      _antwort = antwort;
    });

    // Zum Ergebnis scrollen
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(_scroll.position.maxScrollExtent,
            duration: const Duration(milliseconds: 400), curve: Curves.easeOut);
      }
    });
  }

  /// „Ihr Betrieb“ im Gruß durch die echten Firmendaten ersetzen (falls eingetragen).
  String _signiert(String text) {
    final b = widget.daten.betrieb;
    if (!widget.daten.betriebEingerichtet) return text;
    final signatur = [b.inhaber, b.name].where((t) => t.trim().isNotEmpty).join('\n');
    return text.replaceFirst(RegExp(r'Ihr Betrieb$'), signatur);
  }

  String get _fertigerText => _signiert(_antwort!.ergebnis.alsText());

  String get _betreff {
    for (final (label, wert) in _antwort!.ergebnis.felder) {
      if (label == 'Betreff') return wert;
    }
    return _antwort!.ergebnis.titel;
  }

  /// E-Mail ohne Mailprogramm verschicken (über die Netlify-Funktion).
  Future<void> _direktSenden({required String an, required String betreff, required String text}) async {
    if (!gueltigeEmail(an)) {
      hinweis(context, 'Bitte zuerst die E-Mail-Adresse des Kunden eintragen.');
      _empfaengerFokus.requestFocus();
      return;
    }
    final b = widget.daten.betrieb;
    final eingerichtet = widget.daten.betriebEingerichtet;

    // Ladeanzeige, solange gesendet wird
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const AlertDialog(
        content: Row(children: [
          SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 3)),
          SizedBox(width: 18),
          Expanded(child: Text('E-Mail wird gesendet …')),
        ]),
      ),
    );
    final fehler = await mailDirektSenden(
      an: an,
      betreff: betreff,
      text: text,
      absenderName: eingerichtet ? b.name : '',
      antwortAn: eingerichtet ? b.email : '',
    );
    if (!mounted) return;
    Navigator.of(context).pop(); // Ladeanzeige schließen

    if (fehler != null) {
      await showDialog(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Nicht gesendet'),
          content: Text(fehler),
          actions: [FilledButton(onPressed: () => Navigator.pop(c), child: const Text('OK'))],
        ),
      );
      return;
    }

    await widget.daten.dokumentSpeichern(Dokument(
      typ: a.typ,
      titel: '${_antwort!.ergebnis.titel} (gesendet)',
      text: 'An: $an\nBetreff: $betreff\n\n$text',
    ));
    if (!mounted) return;
    hinweis(
      context,
      gueltigeEmail(eingerichtet ? b.email : '')
          ? 'E-Mail an $an gesendet. Antworten kommen an ${b.email}.'
          : 'E-Mail an $an gesendet. Tipp: Tragen Sie unter „Mein Betrieb“ Ihre E-Mail ein, '
              'damit Antworten des Kunden bei Ihnen ankommen.',
    );
  }

  /// Auswahl, womit die E-Mail verschickt wird. Ein mailto-Link allein reicht
  /// nicht: Im Browser oder ohne eingerichtete Mail-App passiert sonst nichts.
  Future<void> _mailOeffnen() async {
    final an = _empfaenger.text.trim();
    final betreff = _betreff;
    final text = _signiert(_antwort!.ergebnis.text ?? '');

    Future<void> oeffnen(Uri uri, {bool neuerTab = false}) async {
      var ok = false;
      try {
        ok = await launchUrl(
          uri,
          mode: neuerTab ? LaunchMode.externalApplication : LaunchMode.platformDefault,
          webOnlyWindowName: neuerTab ? '_blank' : null,
        );
      } catch (_) {
        ok = false;
      }
      if (!ok && mounted) {
        hinweis(context, 'Das hat nicht geklappt. Nutzen Sie „Text kopieren“ und fügen Sie ihn in Ihre Mail ein.');
      }
    }

    await showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (sheet) {
        Widget option(IconData icon, String titel, String unter, Future<void> Function() aktion) => ListTile(
              leading: Icon(icon, color: navy),
              title: Text(titel, style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text(unter),
              onTap: () async {
                Navigator.pop(sheet);
                await aktion();
              },
            );
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(24, 0, 24, 8),
                child: Text('E-Mail senden mit …', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              ),
              option(Icons.send_rounded, 'Direkt aus der App senden',
                  gueltigeEmail(an) ? 'An $an – ohne Mailprogramm' : 'Dafür oben die E-Mail-Adresse eintragen',
                  () => _direktSenden(an: an, betreff: betreff, text: text)),
              const Divider(indent: 24, endIndent: 24),
              option(Icons.mail_outline, 'Mail-App', 'Standard-Mailprogramm des Geräts',
                  () => oeffnen(mailtoUri(an: an, betreff: betreff, text: text))),
              option(Icons.public, 'Gmail', 'Im Browser, bereits ausgefüllt',
                  () => oeffnen(gmailUri(an: an, betreff: betreff, text: text), neuerTab: true)),
              option(Icons.public, 'Outlook', 'Im Browser, bereits ausgefüllt',
                  () => oeffnen(outlookUri(an: an, betreff: betreff, text: text), neuerTab: true)),
              option(Icons.copy, 'Text kopieren', 'Betreff und Text in die Zwischenablage', () async {
                await Clipboard.setData(ClipboardData(text: 'Betreff: $betreff\n\n$text'));
                if (mounted) hinweis(context, 'Betreff und Text kopiert.');
              }),
              const SizedBox(height: 8),
            ],
          ),
        );
      },
    );
  }

  /// Die Haupt-Buttons unter dem Ergebnis – je nach Assistent.
  List<Widget> _aktionen(BuildContext context) {
    final groesse = FilledButton.styleFrom(minimumSize: const Size.fromHeight(50));
    switch (a.typ) {
      case AssistentTyp.angebot:
        return [
          FilledButton.icon(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => AngebotEditorSeite(
                daten: widget.daten,
                angebot: Angebot.ausKi(_antwort!.ergebnis, nummer: widget.daten.naechsteNummer()),
              ),
            )),
            icon: const Icon(Icons.picture_as_pdf_outlined),
            label: const Text('Angebot für Kunden erstellen'),
            style: groesse,
          ),
        ];
      case AssistentTyp.bericht:
        return [
          FilledButton.icon(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => BerichtEditorSeite(
                daten: widget.daten,
                bericht: Arbeitsbericht.ausKi(_antwort!.ergebnis, nummer: widget.daten.naechsteBerichtNummer()),
              ),
            )),
            icon: const Icon(Icons.draw_outlined),
            label: const Text('Bericht mit Unterschrift erstellen'),
            style: groesse,
          ),
        ];
      case AssistentTyp.email:
        return [
          TextField(
            controller: _empfaenger,
            focusNode: _empfaengerFokus,
            keyboardType: TextInputType.emailAddress,
            decoration: InputDecoration(
              labelText: 'An (E-Mail-Adresse des Kunden)',
              hintText: 'optional',
              prefixIcon: const Icon(Icons.alternate_email),
              isDense: true,
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
            ),
          ),
          const SizedBox(height: 10),
          FilledButton.icon(
            onPressed: _mailOeffnen,
            icon: const Icon(Icons.send_outlined),
            label: const Text('E-Mail senden …'),
            style: groesse,
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () {
              widget.daten.dokumentSpeichern(Dokument(typ: a.typ, titel: _antwort!.ergebnis.titel, text: _fertigerText));
              hinweis(context, 'Unter „Dokumente“ gespeichert.');
            },
            icon: const Icon(Icons.save_alt),
            label: const Text('Speichern'),
            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(50)),
          ),
        ];
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(a.titel)),
      body: ListView(
        controller: _scroll,
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          // Beschreibung
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _IconKachel(icon: a.icon, farbe: a.farbe),
              const SizedBox(width: 14),
              Expanded(
                child: Text(a.beschreibung, style: const TextStyle(color: Colors.black87)),
              ),
            ],
          ),
          const SizedBox(height: 20),

          // Schritt 1: Eingabe
          const _SchrittTitel(nummer: 1, text: 'Sprechen oder tippen'),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Text('Beispiel:', style: TextStyle(color: Colors.black54)),
              for (var i = 0; i < a.beispiele.length; i++)
                ChoiceChip(
                  label: Text(a.beispiele[i].name),
                  selected: _beispiel == i && _eingabe.text == a.beispiele[i].eingabe,
                  onSelected: _aufnahme ? null : (_) => _beispielWaehlen(i),
                ),
            ],
          ),
          const SizedBox(height: 10),
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: _aufnahme ? const Color(0xFFD64545) : Colors.transparent,
                width: 2,
              ),
            ),
            padding: const EdgeInsets.all(14),
            child: Column(
              children: [
                TextField(
                  controller: _eingabe,
                  focusNode: _fokus,
                  readOnly: _aufnahme,
                  minLines: 3,
                  maxLines: 8,
                  onChanged: (_) => setState(() => _antwort = null),
                  decoration: const InputDecoration(
                    hintText: 'Sprechen oder tippen Sie, worum es geht …',
                    border: InputBorder.none,
                  ),
                ),
                const Divider(),
                Row(
                  children: [
                    // Mikrofon: antippen = Aufnahme starten, nochmal = stoppen
                    SizedBox(
                      width: 56,
                      height: 56,
                      child: IconButton.filled(
                        onPressed: _laedt ? null : _aufnahmeUmschalten,
                        icon: Icon(_aufnahme ? Icons.stop : Icons.mic, size: 28),
                        tooltip: _aufnahme ? 'Aufnahme beenden' : 'Sprechen',
                        style: IconButton.styleFrom(
                          backgroundColor: _aufnahme ? const Color(0xFFD64545) : navy,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        _aufnahme
                            ? 'Ich höre zu … Zum Beenden nochmal tippen.'
                            : 'Mikrofon antippen und losreden – oder einfach eintippen.',
                        style: TextStyle(
                          color: _aufnahme ? const Color(0xFFD64545) : Colors.black54,
                          fontSize: 13,
                          fontWeight: _aufnahme ? FontWeight.w600 : FontWeight.normal,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: _aufnahme || _laedt ? null : () => _fokus.requestFocus(),
                      icon: const Icon(Icons.keyboard_outlined),
                      tooltip: 'Tippen',
                    ),
                    IconButton(
                      onPressed: _aufnahme || _laedt || _eingabe.text.isEmpty
                          ? null
                          : () => setState(() {
                                _eingabe.clear();
                                _antwort = null;
                                _fokus.requestFocus();
                              }),
                      icon: const Icon(Icons.backspace_outlined),
                      tooltip: 'Text löschen',
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _aufnahme || _laedt ? null : _erstellen,
            icon: _laedt
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Icon(Icons.auto_awesome),
            label: Text(_laedt ? 'KI schreibt …' : 'Mit KI erstellen'),
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
          ),

          // Schritt 2: Ergebnis
          if (_antwort != null) ...[
            const SizedBox(height: 28),
            _SchrittTitel(nummer: 2, text: a.ergebnisLabel),
            const SizedBox(height: 10),
            if (!_antwort!.ausBeispiel)
              Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF4E5),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Text(
                  'Demo ohne echte KI: Ihr Text wurde nur grob sortiert. In der fertigen App formuliert die KI den Text sauber aus.',
                  style: TextStyle(fontSize: 13),
                ),
              ),
            _ErgebnisKarte(ergebnis: _antwort!.ergebnis),
            const SizedBox(height: 12),
            const Row(
              children: [
                Icon(Icons.verified_user_outlined, size: 18, color: Colors.black54),
                SizedBox(width: 8),
                Expanded(
                  child: Text('Sie behalten die Kontrolle: Prüfen Sie jeden Text vor dem Versenden.',
                      style: TextStyle(color: Colors.black54, fontSize: 13)),
                ),
              ],
            ),
            const SizedBox(height: 16),
            ..._aktionen(context),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: _fertigerText));
                if (context.mounted) hinweis(context, 'In die Zwischenablage kopiert.');
              },
              icon: const Icon(Icons.copy),
              label: const Text('Kopieren'),
              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(50)),
            ),
          ],
        ],
      ),
    );
  }
}

class _SchrittTitel extends StatelessWidget {
  const _SchrittTitel({required this.nummer, required this.text});

  final int nummer;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        CircleAvatar(
          radius: 13,
          backgroundColor: navy,
          foregroundColor: Colors.white,
          child: Text('$nummer', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(text, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
        ),
      ],
    );
  }
}

class _IconKachel extends StatelessWidget {
  const _IconKachel({required this.icon, required this.farbe});

  final IconData icon;
  final Color farbe;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(color: farbe.withAlpha(28), borderRadius: BorderRadius.circular(14)),
      child: Icon(icon, color: farbe),
    );
  }
}

/// Darstellung des Ergebnisses – je nach Assistent etwas anders.
class _ErgebnisKarte extends StatelessWidget {
  const _ErgebnisKarte({required this.ergebnis});

  final Ergebnis ergebnis;

  @override
  Widget build(BuildContext context) {
    final e = ergebnis;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: const Border(left: BorderSide(color: navyLight, width: 4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(e.titel, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          Text(datum(DateTime.now()), style: const TextStyle(color: Colors.black45, fontSize: 13)),
          const SizedBox(height: 14),

          for (final (label, wert) in e.felder)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 96,
                    child: Text(label, style: const TextStyle(color: Colors.black54)),
                  ),
                  Expanded(child: SelectableText(wert, style: const TextStyle(fontWeight: FontWeight.w600))),
                ],
              ),
            ),

          // Angebot: nur die Leistungen – Preise kommen erst im Angebot
          for (var i = 0; i < e.positionen.length; i++)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 10),
              decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: Color(0xFFE6E9EF))),
              ),
              child: Text.rich(TextSpan(children: [
                TextSpan(text: 'Pos. ${i + 1}: ', style: const TextStyle(fontWeight: FontWeight.w700)),
                TextSpan(text: e.positionen[i]),
              ])),
            ),

          // E-Mail: Text
          if (e.text != null) ...[
            const Divider(height: 20),
            SelectableText(e.text!, style: const TextStyle(height: 1.5)),
          ],
        ],
      ),
    );
  }
}
