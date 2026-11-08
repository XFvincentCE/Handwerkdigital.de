import 'package:flutter/material.dart';

// Farben passend zur Website von handwerkdigital.
const navy = Color(0xFF23406E);
const navyLight = Color(0xFF5A7DB5);
const navySoft = Color(0xFFE6ECF6);
const hintergrund = Color(0xFFF4F6FA);

/// Kurzer Hinweis unten am Bildschirm.
void hinweis(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
}

/// Datum im deutschen Format, z. B. 8.11.2026
String datum(DateTime d) => '${d.day}.${d.month}.${d.year}';

/// „vor 5 Min.“, „vor 2 Std.“, „gestern“ …
String seit(DateTime zeit) {
  final d = DateTime.now().difference(zeit);
  if (d.inMinutes < 1) return 'gerade eben';
  if (d.inMinutes < 60) return 'vor ${d.inMinutes} Min.';
  if (d.inHours < 24) return 'vor ${d.inHours} Std.';
  if (d.inDays == 1) return 'gestern';
  return 'vor ${d.inDays} Tagen';
}
