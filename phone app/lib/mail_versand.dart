import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

// ------------------------------------------------------------
// E-Mail direkt aus der App senden – über die Netlify-Funktion
// „mail-senden“ (Versand mit Resend).
//
// Adresse und Schlüssel kommen beim Starten/Bauen dazu:
//   flutter run --dart-define-from-file=dart_defines.json
// (Die Datei dart_defines.json steht NICHT in Git.)
// ------------------------------------------------------------

const mailFunktionUrl = String.fromEnvironment(
  'MAIL_FUNKTION_URL',
  defaultValue: 'https://rainbow-piroshki-d79063.netlify.app/.netlify/functions/mail-senden',
);
const appSchluessel = String.fromEnvironment('APP_SCHLUESSEL');

bool get direktversandEingerichtet => appSchluessel.isNotEmpty;

final _email = RegExp(r'^[^\s@<>,;]+@[^\s@<>,;]+\.[^\s@<>,;]{2,}$');
bool gueltigeEmail(String s) => _email.hasMatch(s.trim());

/// Sendet die E-Mail. Gibt `null` zurück, wenn alles geklappt hat –
/// sonst eine verständliche Fehlermeldung.
Future<String?> mailDirektSenden({
  required String an,
  required String betreff,
  required String text,
  String absenderName = '',
  String antwortAn = '',
  String url = mailFunktionUrl,
  String schluessel = appSchluessel,
  http.Client? client,
}) async {
  if (schluessel.isEmpty) {
    return 'Der Direktversand ist in dieser App-Version noch nicht eingerichtet.';
  }
  if (!gueltigeEmail(an)) return 'Bitte eine gültige E-Mail-Adresse des Kunden eintragen.';

  final c = client ?? http.Client();
  try {
    final res = await c
        .post(
          Uri.parse(url),
          headers: {'Content-Type': 'application/json', 'X-App-Schluessel': schluessel},
          body: jsonEncode({
            'an': an.trim(),
            'betreff': betreff,
            'text': text,
            'absenderName': absenderName,
            if (gueltigeEmail(antwortAn)) 'antwortAn': antwortAn.trim(),
          }),
        )
        .timeout(const Duration(seconds: 20));
    if (res.statusCode == 200) return null;
    try {
      final fehler = jsonDecode(utf8.decode(res.bodyBytes))['fehler'];
      if (fehler is String && fehler.isNotEmpty) return fehler;
    } catch (_) {}
    return 'Die E-Mail konnte nicht versendet werden (Fehler ${res.statusCode}).';
  } on TimeoutException {
    return 'Keine Antwort vom Server. Bitte die Internetverbindung prüfen.';
  } catch (_) {
    return 'Keine Verbindung zum Server. Bitte die Internetverbindung prüfen.';
  } finally {
    if (client == null) c.close();
  }
}
