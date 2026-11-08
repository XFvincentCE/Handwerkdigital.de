import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:handwerk_demo/angebot_pdf.dart';
import 'package:handwerk_demo/daten.dart';
import 'package:handwerk_demo/ki_simulation.dart';
import 'package:handwerk_demo/main.dart';

// Hohes Handy-Format, damit alle Elemente sichtbar sind
void handyFormat(WidgetTester tester) {
  tester.view.physicalSize = const Size(1170, 4200);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

Future<AppDaten> leereDaten() async {
  SharedPreferences.setMockInitialValues({});
  return AppDaten.laden();
}

Assistent assistent(AssistentTyp typ) => assistenten.firstWhere((a) => a.typ == typ);

void main() {
  testWidgets('Startseite zeigt die drei Assistenten', (tester) async {
    handyFormat(tester);
    await tester.pumpWidget(HandwerkApp(daten: await leereDaten()));

    expect(find.text('Angebots-Assistent'), findsOneWidget);
    expect(find.text('Arbeitsbericht-Assistent'), findsOneWidget);
    expect(find.text('E-Mail-Assistent'), findsOneWidget);
    expect(find.text('Firmendaten eintragen'), findsOneWidget);
  });

  testWidgets('Angebot: KI-Ergebnis → Editor mit Kunde, Mengen und Summen', (tester) async {
    handyFormat(tester);
    tester.view.physicalSize = const Size(1170, 9000); // ganzer Editor auf einmal sichtbar
    await tester.pumpWidget(HandwerkApp(daten: await leereDaten()));

    await tester.tap(find.text('Angebots-Assistent'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mit KI erstellen'));
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();

    expect(find.text('Angebot – Bad Familie Krämer'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'Preis').at(1), '640');
    await tester.pump();

    await tester.tap(find.text('Angebot für Kunden erstellen'));
    await tester.pumpAndSettle();

    // Editor: Kunde und Nummer übernommen, 8 m² für 640 € → 80 €/m²
    expect(find.text('Angebot AN-${DateTime.now().year}-001'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Familie Krämer'), findsOneWidget);
    expect(find.text('Sehr geehrte Familie Krämer,\n\nvielen Dank für Ihre Anfrage. '
        'Gerne bieten wir Ihnen die folgenden Leistungen an:'), findsOneWidget);
    expect(find.widgetWithText(TextField, '80,00'), findsOneWidget);
    expect(find.text('640,00 €'), findsWidgets); // Netto
    expect(find.text('761,60 €'), findsOneWidget); // Brutto mit 19 % MwSt.
  });

  testWidgets('Eigenen Text eintippen und daraus E-Mail erstellen', (tester) async {
    handyFormat(tester);
    await tester.pumpWidget(HandwerkApp(daten: await leereDaten()));

    await tester.tap(find.text('E-Mail-Assistent'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Text löschen'));
    await tester.pump();
    await tester.enterText(find.byType(TextField).first, 'Frau Schulz, Rechnung kommt nächste Woche');
    await tester.tap(find.text('Mit KI erstellen'));
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();

    expect(find.text('E-Mail an Frau Schulz'), findsOneWidget);
    expect(find.textContaining('Demo ohne echte KI'), findsOneWidget);
  });

  testWidgets('Mikrofon ohne Spracherkennung fällt auf Tippen zurück', (tester) async {
    handyFormat(tester);
    await tester.pumpWidget(HandwerkApp(daten: await leereDaten()));

    await tester.tap(find.text('Arbeitsbericht-Assistent'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Sprechen'));
    // Die Antwort der (hier fehlenden) Spracherkennung kommt außerhalb der Test-Uhr an
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 200)));
      await tester.pump(const Duration(milliseconds: 200));
    }

    expect(find.textContaining('Bitte tippen Sie den Text ein'), findsOneWidget);
  });

  group('Angebot', () {
    test('wird aus dem KI-Ergebnis mit Kunde, Mengen und Preisen erstellt', () {
      final e = assistent(AssistentTyp.angebot).beispiele.first.ergebnis;
      final a = Angebot.ausKi(e, ['500', '640', '', ''], nummer: 'AN-2026-001');

      expect(a.kundeName, 'Familie Krämer');
      expect(a.betreff, 'Bad');
      expect(a.positionen[1].menge, 8);
      expect(a.positionen[1].einheit, 'm²');
      expect(a.positionen[1].einzelpreis, 80);
      expect(a.netto, 1140);
      expect(a.brutto(const Betrieb()), closeTo(1356.6, 0.001));
      expect(a.brutto(const Betrieb(kleinunternehmer: true)), 1140);
    });

    test('Zahlwörter werden zu Mengen', () {
      final e = assistent(AssistentTyp.angebot).beispiele[1].ergebnis;
      final a = Angebot.ausKi(e, const [], nummer: 'X');
      expect(a.kundeName, 'Familie Schneider');
      expect(a.positionen.first.menge, 4);
      expect(a.positionen.first.einheit, 'Stk.');
    });

    test('Formatierung', () {
      expect(euro(1234.5), '1.234,50 €');
      expect(zahl(8), '8');
      expect(zahl(2.5), '2,5');
      expect(zahlLesen('1.234,50'), 1234.5);
      expect(zahlLesen('450'), 450);
    });

    test('wird gespeichert und nach Neustart wieder geladen', () async {
      final d = await leereDaten();
      final a = Angebot(
        nummer: d.naechsteNummer(),
        datum: DateTime(2026, 11, 8),
        kundeName: 'Familie Krämer',
        positionen: [Position(beschreibung: 'Fliesen', menge: 8, einheit: 'm²', einzelpreis: 80)],
      );
      await d.angebotSpeichern(a);
      await d.betriebSpeichern(const Betrieb(name: 'Elektro Test'));

      final neu = await AppDaten.laden(); // gleicher Speicher, neue Instanz
      expect(neu.angebote.single.kundeName, 'Familie Krämer');
      expect(neu.angebote.single.positionen.single.gesamt, 640);
      expect(neu.betrieb.name, 'Elektro Test');
      expect(neu.naechsteNummer(), endsWith('-002'));
    });

    test('PDF wird erzeugt (mit Umlauten und €)', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      final e = assistent(AssistentTyp.angebot).beispiele.first.ergebnis;
      final a = Angebot.ausKi(e, ['500', '640', '350', '95'], nummer: 'AN-2026-001')
        ..kundeStrasse = 'Lindenweg 4'
        ..kundePlzOrt = '72764 Reutlingen';
      final bytes = await angebotPdf(a, Betrieb.demo);

      expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
      expect(bytes.length, greaterThan(5000));
      expect(dateiname(a), 'Angebot_AN-2026-001_Familie_Krämer.pdf');
    });
  });

  test('Simulierte KI sortiert eigenen Arbeitsbericht', () {
    final antwort = kiErstellen(assistent(AssistentTyp.bericht), 'Bei Huber, 1,5 Stunden, Lampe getauscht, 2 Meter Kabel');

    expect(antwort.ausBeispiel, isFalse);
    expect(antwort.ergebnis.titel, 'Arbeitsbericht – Huber');
    expect(antwort.ergebnis.felder, contains(('Arbeitszeit', '1,5 Std.')));
    expect(antwort.ergebnis.felder, contains(('Material', '2 Meter Kabel')));
    expect(antwort.ergebnis.felder, contains(('Tätigkeiten', 'Lampe getauscht')));
  });

  test('Simulierte KI erkennt Anrede in E-Mail', () {
    final antwort = kiErstellen(assistent(AssistentTyp.email), 'Frau Schulz, Rechnung kommt nächste Woche');

    expect(antwort.ergebnis.titel, 'E-Mail an Frau Schulz');
    expect(antwort.ergebnis.text, startsWith('Sehr geehrte Frau Schulz,'));
    expect(antwort.ergebnis.text, contains('Rechnung kommt nächste Woche.'));
  });
}
