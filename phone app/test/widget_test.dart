import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:handwerk_demo/mail_versand.dart';

import 'package:handwerk_demo/angebot_pdf.dart';
import 'package:handwerk_demo/assistent_seite.dart';
import 'package:handwerk_demo/bericht_pdf.dart';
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

// Kleinstes gültiges PNG (1×1 Pixel) als Ersatz für eine echte Unterschrift
final _minimalPng = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==');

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

    // Assistent zeigt nur die Leistungen – keine Preisfelder
    expect(find.text('Angebot – Bad Familie Krämer'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Preis'), findsNothing);

    await tester.tap(find.text('Angebot für Kunden erstellen'));
    await tester.pumpAndSettle();

    // Editor: Kunde, Nummer und Mengen übernommen, Preise noch offen
    expect(find.text('Angebot AN-${DateTime.now().year}-001'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Familie Krämer'), findsOneWidget);
    expect(find.text('Sehr geehrte Familie Krämer,\n\nvielen Dank für Ihre Anfrage. '
        'Gerne bieten wir Ihnen die folgenden Leistungen an:'), findsOneWidget);
    expect(find.text('Preis offen'), findsNWidgets(4));

    // Preis erst jetzt eintragen: 8 m² × 80 € = 640 € netto
    await tester.enterText(find.widgetWithText(TextField, 'Einzelpreis').at(1), '80');
    await tester.pump();
    expect(find.text('Preis offen'), findsNWidgets(3));
    expect(find.text('640,00 €'), findsWidgets);
    expect(find.text('761,60 €'), findsOneWidget); // Brutto mit 19 % MwSt.

    // Speichern mit fehlenden Preisen fragt nach
    await tester.tap(find.text('Als PDF speichern'));
    await tester.pumpAndSettle();
    expect(find.text('Preise fehlen noch'), findsOneWidget);
    expect(find.textContaining('Bei 3 Positionen fehlt noch der Preis'), findsOneWidget);
    await tester.tap(find.text('Preise eintragen'));
    await tester.pumpAndSettle();
    expect(find.text('Preise fehlen noch'), findsNothing);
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
      final a = Angebot.ausKi(e, nummer: 'AN-2026-001');

      expect(a.kundeName, 'Familie Krämer');
      expect(a.betreff, 'Bad');
      expect(a.positionen[1].menge, 8);
      expect(a.positionen[1].einheit, 'm²');
      // Aus der KI kommen keine Preise – die trägt der Handwerker ein
      expect(a.positionen.every((p) => p.einzelpreis == 0), isTrue);
      a.positionen[0].einzelpreis = 500;
      a.positionen[1].einzelpreis = 80;
      expect(a.netto, 1140);
      expect(a.brutto(const Betrieb()), closeTo(1356.6, 0.001));
      expect(a.brutto(const Betrieb(kleinunternehmer: true)), 1140);
    });

    test('Zahlwörter werden zu Mengen', () {
      final e = assistent(AssistentTyp.angebot).beispiele[1].ergebnis;
      final a = Angebot.ausKi(e, nummer: 'X');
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
      final a = Angebot.ausKi(e, nummer: 'AN-2026-001')
        ..kundeStrasse = 'Lindenweg 4'
        ..kundePlzOrt = '72764 Reutlingen';
      for (final (i, preis) in [500.0, 80.0, 350.0, 95.0].indexed) {
        a.positionen[i].einzelpreis = preis;
      }
      final bytes = await angebotPdf(a, Betrieb.demo);

      expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
      expect(bytes.length, greaterThan(5000));
      expect(dateiname(a), 'Angebot_AN-2026-001_Familie_Krämer.pdf');
    });
  });

  testWidgets('Arbeitsbericht: KI-Ergebnis → Editor mit Unterschriftsfeld', (tester) async {
    handyFormat(tester);
    tester.view.physicalSize = const Size(1170, 9000); // ganzer Editor auf einmal sichtbar
    await tester.pumpWidget(HandwerkApp(daten: await leereDaten()));

    await tester.tap(find.text('Arbeitsbericht-Assistent'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mit KI erstellen'));
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bericht mit Unterschrift erstellen'));
    await tester.pumpAndSettle();

    // Daten aus der KI übernommen
    expect(find.text('Bericht AB-${DateTime.now().year}-001'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Müller'), findsOneWidget);
    expect(find.widgetWithText(TextField, '3 m NYM-J 3x1,5 mm²'), findsOneWidget);
    expect(find.widgetWithText(TextField, '2'), findsOneWidget);

    // Arbeitszeit mit + erhöhen
    await tester.tap(find.byTooltip('Eine halbe Stunde mehr'));
    await tester.pump();
    expect(find.widgetWithText(TextField, '2,5'), findsOneWidget);

    // Ohne Unterschrift speichern → Nachfrage
    await tester.tap(find.text('Als PDF speichern'));
    await tester.pumpAndSettle();
    expect(find.text('Noch keine Unterschrift'), findsOneWidget);
    await tester.tap(find.text('Unterschreiben lassen'));
    await tester.pumpAndSettle();

    // Unterschreiben: Strich ins Feld ziehen
    expect(find.text('Hier mit dem Finger unterschreiben'), findsOneWidget);
    await tester.drag(find.text('Hier mit dem Finger unterschreiben'), const Offset(120, 20));
    await tester.pump();
    expect(find.text('Hier mit dem Finger unterschreiben'), findsNothing);
    await tester.tap(find.text('Unterschrift löschen'));
    await tester.pump();
    expect(find.text('Hier mit dem Finger unterschreiben'), findsOneWidget);
  });

  testWidgets('E-Mail senden bietet Mail-App, Gmail, Outlook und Kopieren', (tester) async {
    handyFormat(tester);
    await tester.pumpWidget(HandwerkApp(daten: await leereDaten()));

    await tester.tap(find.text('E-Mail-Assistent'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mit KI erstellen'));
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();

    expect(find.widgetWithText(TextField, 'An (E-Mail-Adresse des Kunden)'), findsOneWidget);
    await tester.tap(find.text('E-Mail senden …'));
    await tester.pumpAndSettle();
    for (final option in ['Direkt aus der App senden', 'Mail-App', 'Gmail', 'Outlook', 'Text kopieren']) {
      expect(find.text(option), findsOneWidget);
    }
    expect(find.text('Dafür oben die E-Mail-Adresse eintragen'), findsOneWidget);

    // Ohne Empfänger: Hinweis statt Versand
    await tester.tap(find.text('Direkt aus der App senden'));
    await tester.pumpAndSettle();
    expect(find.text('Bitte zuerst die E-Mail-Adresse des Kunden eintragen.'), findsOneWidget);
  });

  group('Direktversand', () {
    test('schickt Empfänger, Betreff, Text und Schlüssel an die Funktion', () async {
      late http.Request anfrage;
      final client = MockClient((req) async {
        anfrage = req;
        return http.Response('{"ok":true}', 200);
      });
      final fehler = await mailDirektSenden(
        an: ' kunde@example.com ',
        betreff: 'Terminbestätigung',
        text: 'Grüße',
        absenderName: 'Elektro Müller',
        antwortAn: 'info@mueller.de',
        url: 'https://test/mail',
        schluessel: 'geheim',
        client: client,
      );

      expect(fehler, isNull);
      expect(anfrage.headers['X-App-Schluessel'], 'geheim');
      final body = jsonDecode(anfrage.body);
      expect(body['an'], 'kunde@example.com');
      expect(body['betreff'], 'Terminbestätigung');
      expect(body['antwortAn'], 'info@mueller.de');
    });

    test('gibt die Fehlermeldung des Servers verständlich weiter', () async {
      final client = MockClient((_) async => http.Response.bytes(
          utf8.encode('{"fehler":"Der Mailversand ist noch nicht eingerichtet."}'), 503));
      final fehler = await mailDirektSenden(
          an: 'kunde@example.com', betreff: 'x', text: 'y', url: 'https://test/mail', schluessel: 'g', client: client);
      expect(fehler, 'Der Mailversand ist noch nicht eingerichtet.');
    });

    test('ohne Verbindung, ohne Schlüssel oder mit falscher Adresse: klare Meldung', () async {
      final kaputt = MockClient((_) async => throw http.ClientException('offline'));
      expect(
          await mailDirektSenden(an: 'kunde@example.com', betreff: 'x', text: 'y', schluessel: 'g', client: kaputt),
          contains('Internetverbindung'));
      expect(await mailDirektSenden(an: 'kunde@example.com', betreff: 'x', text: 'y', schluessel: ''),
          contains('noch nicht eingerichtet'));
      expect(await mailDirektSenden(an: 'kein-mail', betreff: 'x', text: 'y', schluessel: 'g'),
          contains('gültige E-Mail-Adresse'));
    });
  });

  group('Arbeitsbericht', () {
    test('wird aus dem KI-Ergebnis erstellt', () {
      final e = assistent(AssistentTyp.bericht).beispiele.first.ergebnis;
      final r = Arbeitsbericht.ausKi(e, nummer: 'AB-2026-001');

      expect(r.kundeName, 'Müller');
      expect(r.taetigkeiten, 'FI-Schutzschalter getauscht\nSteckdose in der Küche instand gesetzt');
      expect(r.material, ['3 m NYM-J 3x1,5 mm²']);
      expect(r.stunden, 2);
      expect(r.unterschrieben, isFalse);
    });

    test('wird mit Unterschrift gespeichert und wieder geladen', () async {
      final d = await leereDaten();
      final r = Arbeitsbericht(
        nummer: d.naechsteBerichtNummer(),
        datum: DateTime(2026, 11, 10),
        kundeName: 'Müller',
        taetigkeiten: 'FI getauscht',
        stunden: 2.5,
        unterschrift: Uint8List.fromList(_minimalPng),
        unterschriftName: 'Herr Müller',
      );
      await d.berichtSpeichern(r);

      final neu = await AppDaten.laden();
      expect(neu.berichte.single.unterschrieben, isTrue);
      expect(neu.berichte.single.unterschrift, _minimalPng);
      expect(neu.berichte.single.stunden, 2.5);
      expect(neu.naechsteBerichtNummer(), endsWith('-002'));
    });

    test('PDF wird erzeugt – mit und ohne Unterschrift', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      final r = Arbeitsbericht.ausKi(assistent(AssistentTyp.bericht).beispiele.first.ergebnis, nummer: 'AB-2026-001');
      final ohne = await berichtPdf(r, Betrieb.demo);
      r.unterschrift = Uint8List.fromList(_minimalPng);
      final mit = await berichtPdf(r, Betrieb.demo);

      expect(String.fromCharCodes(ohne.take(5)), '%PDF-');
      expect(mit.length, greaterThan(ohne.length)); // Bild ist eingebettet
      expect(berichtDateiname(r), 'Arbeitsbericht_AB-2026-001_Müller.pdf');
    });
  });

  test('mailto-Link kodiert Umlaute und Zeilenumbrüche', () {
    final uri = mailtoUri(an: 'kunde@example.com', betreff: 'Terminbestätigung', text: 'Hallo,\n\nGrüße');
    final s = uri.toString();
    expect(s, startsWith('mailto:kunde%40example.com?subject=Terminbest%C3%A4tigung'));
    expect(s, contains('body=Hallo%2C%0A%0AGr%C3%BC%C3%9Fe'));

    final gmail = gmailUri(an: 'kunde@example.com', betreff: 'Terminbestätigung', text: 'Hallo,\nGrüße');
    expect(gmail.host, 'mail.google.com');
    expect(gmail.queryParameters['view'], 'cm');
    expect(gmail.queryParameters['to'], 'kunde@example.com');
    expect(gmail.queryParameters['su'], 'Terminbestätigung');
    expect(gmail.queryParameters['body'], 'Hallo,\nGrüße');

    final outlook = outlookUri(betreff: 'Test', text: 'Text');
    expect(outlook.toString(), startsWith('https://outlook.live.com/mail/0/deeplink/compose?'));
    expect(outlook.queryParameters['subject'], 'Test');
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
