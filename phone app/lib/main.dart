import 'package:device_preview/device_preview.dart';
import 'package:device_preview/presets.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'assistent_seite.dart';
import 'bericht_pdf.dart';
import 'betrieb_seite.dart';
import 'daten.dart';
import 'ki_simulation.dart';
import 'pdf_vorschau.dart';
import 'stil.dart';

// ------------------------------------------------------------
// handwerkdigital. – KI-Büro (Demo)
// Drei KI-Helfer für den Papierkram: Angebote, Arbeitsberichte
// und E-Mails. Die KI ist in dieser Demo noch simuliert.
// ------------------------------------------------------------

Future<void> main() async {
  // Zeigt die App im Browser in einem Handy-Rahmen (iPhone 16).
  // Auf echten Handys/Emulatoren und im Release-Build ist der Rahmen aus.
  DevicePreview.enable(enabled: kIsWeb && !kReleaseMode, padding: const EdgeInsets.all(12));
  WidgetsFlutterBinding.ensureInitialized();
  final daten = await AppDaten.laden();
  runApp(HandwerkApp(daten: daten));
  DevicePreview.maybeController?.applyPreset(DevicePresets.iPhone16);
}

class HandwerkApp extends StatelessWidget {
  const HandwerkApp({super.key, required this.daten});

  final AppDaten daten;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'KI-Büro – handwerkdigital',
      debugShowCheckedModeBanner: false,
      // Deutsche Systemtexte (Kalender, „Abbrechen“ usw.)
      locale: const Locale('de'),
      supportedLocales: const [Locale('de')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: navy, primary: navy),
        scaffoldBackgroundColor: hintergrund,
        appBarTheme: const AppBarTheme(
          backgroundColor: hintergrund,
          surfaceTintColor: Colors.transparent,
          centerTitle: false,
        ),
      ),
      home: StartSeite(daten: daten),
    );
  }
}

class StartSeite extends StatefulWidget {
  const StartSeite({super.key, required this.daten});

  final AppDaten daten;

  @override
  State<StartSeite> createState() => _StartSeiteState();
}

class _StartSeiteState extends State<StartSeite> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.daten,
      builder: (context, _) {
        final anzahl = widget.daten.anzahlDokumente;
        return Scaffold(
          body: SafeArea(
            child: IndexedStack(
              index: _tab,
              children: [
                BueroSeite(daten: widget.daten),
                DokumenteSeite(daten: widget.daten),
              ],
            ),
          ),
          bottomNavigationBar: NavigationBar(
            selectedIndex: _tab,
            onDestinationSelected: (i) => setState(() => _tab = i),
            destinations: [
              const NavigationDestination(
                icon: Icon(Icons.auto_awesome_outlined),
                selectedIcon: Icon(Icons.auto_awesome),
                label: 'KI-Büro',
              ),
              NavigationDestination(
                icon: Badge(
                  isLabelVisible: anzahl > 0,
                  label: Text('$anzahl'),
                  child: const Icon(Icons.folder_outlined),
                ),
                selectedIcon: const Icon(Icons.folder),
                label: 'Dokumente',
              ),
            ],
          ),
        );
      },
    );
  }
}

// ------------------------------------------------------------
// Tab 1: KI-Büro mit den drei Assistenten
// ------------------------------------------------------------

class BueroSeite extends StatelessWidget {
  const BueroSeite({super.key, required this.daten});

  final AppDaten daten;

  @override
  Widget build(BuildContext context) {
    final anzahl = daten.anzahlDokumente;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 8, 24),
      children: [
        Row(
          children: [
            Expanded(
              child: Text.rich(
                const TextSpan(children: [
                  TextSpan(text: 'handwerk', style: TextStyle(fontWeight: FontWeight.w500)),
                  TextSpan(text: 'digital', style: TextStyle(fontWeight: FontWeight.w800)),
                  TextSpan(text: '.', style: TextStyle(color: navyLight, fontWeight: FontWeight.w800)),
                ]),
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            IconButton(
              tooltip: 'Mein Betrieb',
              icon: const Icon(Icons.storefront_outlined),
              onPressed: () => Navigator.of(context)
                  .push(MaterialPageRoute(builder: (_) => BetriebSeite(daten: daten))),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Padding(
          padding: const EdgeInsets.only(right: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Kopfkarte
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [navy, Color(0xFF34588F)]),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Ihr KI-Büro',
                              style: TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w800)),
                          const SizedBox(height: 4),
                          const Text('Weniger Papierkram, schneller zur Rechnung.',
                              style: TextStyle(color: Colors.white70)),
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: Colors.white24,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              anzahl == 1 ? '1 Dokument gespeichert' : '$anzahl Dokumente gespeichert',
                              style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const CircleAvatar(
                      radius: 30,
                      backgroundColor: Colors.white24,
                      child: Icon(Icons.auto_awesome, color: Colors.white, size: 30),
                    ),
                  ],
                ),
              ),

              // Hinweis: Firmendaten einrichten
              if (!daten.betriebEingerichtet)
                Card(
                  elevation: 0,
                  margin: const EdgeInsets.only(top: 12),
                  color: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  child: ListTile(
                    leading: const Icon(Icons.storefront_outlined, color: navy),
                    title: const Text('Firmendaten eintragen', style: TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: const Text('Für den Briefkopf Ihrer Angebote'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.of(context)
                        .push(MaterialPageRoute(builder: (_) => BetriebSeite(daten: daten))),
                  ),
                ),

              const SizedBox(height: 22),
              const Text('Ihre Assistenten', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              const SizedBox(height: 10),

              for (final a in assistenten)
                _AssistentKarte(
                  assistent: a,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => AssistentSeite(assistent: a, daten: daten)),
                  ),
                ),

              const SizedBox(height: 8),
              const Text(
                'Demo-Version: Die KI ist noch simuliert. Die Spracheingabe nutzt die Spracherkennung Ihres Geräts.',
                style: TextStyle(color: Colors.black45, fontSize: 12),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _AssistentKarte extends StatelessWidget {
  const _AssistentKarte({required this.assistent, required this.onTap});

  final Assistent assistent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final a = assistent;
    return Card(
      elevation: 0,
      color: Colors.white,
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                width: 54,
                height: 54,
                decoration: BoxDecoration(
                  color: a.farbe.withAlpha(28),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(a.icon, color: a.farbe, size: 28),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(a.titel, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 2),
                    Text(a.kurz, style: const TextStyle(color: Colors.black54)),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, color: Colors.black38),
            ],
          ),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------
// Tab 2: Gespeicherte Angebote (PDF) und Texte
// ------------------------------------------------------------

class DokumenteSeite extends StatelessWidget {
  const DokumenteSeite({super.key, required this.daten});

  final AppDaten daten;

  IconData _icon(AssistentTyp typ) => assistenten.firstWhere((a) => a.typ == typ).icon;
  Color _farbe(AssistentTyp typ) => assistenten.firstWhere((a) => a.typ == typ).farbe;

  Future<bool> _loeschenBestaetigen(BuildContext context, String was) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Löschen?'),
        content: Text('„$was“ wird endgültig gelöscht.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Abbrechen')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Löschen')),
        ],
      ),
    );
    return ok ?? false;
  }

  void _textAnzeigen(BuildContext context, Dokument d) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(d.titel, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
              Text('Erstellt ${seit(d.zeit)}', style: const TextStyle(color: Colors.black54)),
              const Divider(height: 24),
              Flexible(
                child: SingleChildScrollView(
                  child: SelectableText(d.text, style: const TextStyle(height: 1.5)),
                ),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: d.text));
                  if (sheetContext.mounted) Navigator.pop(sheetContext);
                  if (context.mounted) hinweis(context, 'In die Zwischenablage kopiert.');
                },
                icon: const Icon(Icons.copy),
                label: const Text('Kopieren'),
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _karte({
    required Widget leading,
    required String titel,
    required String unter,
    required VoidCallback onTap,
    required VoidCallback onLoeschen,
  }) {
    return Card(
      elevation: 0,
      color: Colors.white,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ListTile(
        contentPadding: const EdgeInsets.fromLTRB(16, 6, 4, 6),
        leading: leading,
        title: Text(titel, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(unter),
        trailing: IconButton(
          tooltip: 'Löschen',
          icon: const Icon(Icons.delete_outline),
          onPressed: onLoeschen,
        ),
        onTap: onTap,
      ),
    );
  }

  Widget _kachel(IconData icon, Color farbe) => Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(color: farbe.withAlpha(28), borderRadius: BorderRadius.circular(12)),
        child: Icon(icon, color: farbe),
      );

  @override
  Widget build(BuildContext context) {
    final leer = daten.angebote.isEmpty && daten.berichte.isEmpty && daten.dokumente.isEmpty;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        Text('Dokumente',
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 12),
        if (leer)
          const Padding(
            padding: EdgeInsets.only(top: 60),
            child: Column(
              children: [
                Icon(Icons.folder_open, size: 56, color: Colors.black26),
                SizedBox(height: 12),
                Text('Noch nichts gespeichert.', style: TextStyle(fontWeight: FontWeight.w600)),
                SizedBox(height: 4),
                Text('Erstellen Sie im KI-Büro Ihr erstes Angebot.',
                    style: TextStyle(color: Colors.black54)),
              ],
            ),
          ),

        if (daten.angebote.isNotEmpty) ...[
          const Text('Angebote (PDF)', style: TextStyle(fontWeight: FontWeight.w700, color: Colors.black54)),
          const SizedBox(height: 8),
          for (final a in daten.angebote)
            _karte(
              leading: _kachel(Icons.picture_as_pdf_outlined, const Color(0xFFC62828)),
              titel: '${a.nummer} · ${a.kundeName}',
              unter: '${euro(a.brutto(daten.betrieb))} · ${datumLang(a.datum)}',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => angebotVorschau(a, daten)),
              ),
              onLoeschen: () async {
                if (await _loeschenBestaetigen(context, 'Angebot ${a.nummer}')) {
                  await daten.angebotLoeschen(a);
                }
              },
            ),
          const SizedBox(height: 14),
        ],

        if (daten.berichte.isNotEmpty) ...[
          const Text('Arbeitsberichte (PDF)', style: TextStyle(fontWeight: FontWeight.w700, color: Colors.black54)),
          const SizedBox(height: 8),
          for (final r in daten.berichte)
            _karte(
              leading: _kachel(Icons.assignment_turned_in_outlined, const Color(0xFF2F7D5B)),
              titel: '${r.nummer} · ${r.kundeName}',
              unter: '${datumLang(r.datum)} · ${stundenText(r.stunden)} · '
                  '${r.unterschrieben ? 'unterschrieben ✓' : 'nicht unterschrieben'}',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => berichtVorschau(r, daten)),
              ),
              onLoeschen: () async {
                if (await _loeschenBestaetigen(context, 'Arbeitsbericht ${r.nummer}')) {
                  await daten.berichtLoeschen(r);
                }
              },
            ),
          const SizedBox(height: 14),
        ],

        if (daten.dokumente.isNotEmpty) ...[
          const Text('Texte', style: TextStyle(fontWeight: FontWeight.w700, color: Colors.black54)),
          const SizedBox(height: 8),
          for (final d in daten.dokumente)
            _karte(
              leading: _kachel(_icon(d.typ), _farbe(d.typ)),
              titel: d.titel,
              unter: seit(d.zeit),
              onTap: () => _textAnzeigen(context, d),
              onLoeschen: () async {
                if (await _loeschenBestaetigen(context, d.titel)) {
                  await daten.dokumentLoeschen(d);
                }
              },
            ),
        ],
      ],
    );
  }
}
