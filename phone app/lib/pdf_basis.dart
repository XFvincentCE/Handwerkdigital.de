import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'daten.dart';

// ------------------------------------------------------------
// Gemeinsame Bausteine für alle PDFs (Angebot, Arbeitsbericht):
// Schriften, Farben, Briefkopf, Fußzeile.
// ------------------------------------------------------------

const pdfNavy = PdfColor.fromInt(0xFF23406E);
const pdfGrau = PdfColor.fromInt(0xFF6B7280);
const pdfHellgrau = PdfColor.fromInt(0xFFE5E7EB);
const pdfZeile = PdfColor.fromInt(0xFFF5F7FA);

const pdfKlein = pw.TextStyle(fontSize: 8, color: pdfGrau);
const pdfNormal = pw.TextStyle(fontSize: 10.5, lineSpacing: 2);

pw.Font? _regular;
pw.Font? _bold;

/// Neues PDF-Dokument mit Source Sans 3 (kann Umlaute und €).
Future<pw.Document> pdfDokument({required String titel, required Betrieb betrieb}) async {
  _regular ??= pw.Font.ttf(await rootBundle.load('assets/fonts/SourceSans3-Regular.ttf'));
  _bold ??= pw.Font.ttf(await rootBundle.load('assets/fonts/SourceSans3-Bold.ttf'));
  return pw.Document(
    title: titel,
    author: betrieb.name,
    creator: 'handwerkdigital. KI-Büro',
    theme: pw.ThemeData.withFont(base: _regular!, bold: _bold!),
  );
}

const pdfRand = pw.EdgeInsets.fromLTRB(56, 44, 48, 40);

String dateinameTeil(String text) => text.replaceAll(RegExp(r'[^A-Za-z0-9ÄÖÜäöüß]+'), '_');

/// Briefkopf auf der ersten Seite.
pw.Widget pdfBriefkopf(Betrieb b) {
  const kontakt = pw.TextStyle(fontSize: 8.5, color: pdfGrau, lineSpacing: 1.5);
  return pw.Container(
    margin: const pw.EdgeInsets.only(bottom: 28),
    padding: const pw.EdgeInsets.only(bottom: 10),
    decoration: const pw.BoxDecoration(
      border: pw.Border(bottom: pw.BorderSide(color: pdfNavy, width: 2)),
    ),
    child: pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.end,
      children: [
        pw.Expanded(
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(b.name, style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold, color: pdfNavy)),
              if (b.inhaber.isNotEmpty) pw.Text('Inhaber: ${b.inhaber}', style: kontakt),
            ],
          ),
        ),
        pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.end,
          children: [
            for (final z in [
              b.strasse,
              b.plzOrt,
              if (b.telefon.isNotEmpty) 'Tel. ${b.telefon}',
              b.email,
            ].where((t) => t.isNotEmpty))
              pw.Text(z, style: kontakt),
          ],
        ),
      ],
    ),
  );
}

/// Kopfzeile ab Seite 2.
pw.Widget pdfFolgeKopf(Betrieb b, String rechts) => pw.Container(
      margin: const pw.EdgeInsets.only(bottom: 16),
      padding: const pw.EdgeInsets.only(bottom: 4),
      decoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: pdfHellgrau))),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(b.name, style: const pw.TextStyle(fontSize: 9, color: pdfGrau)),
          pw.Text(rechts, style: const pw.TextStyle(fontSize: 9, color: pdfGrau)),
        ],
      ),
    );

/// Fußzeile mit Kontakt, Bank, Steuernummer und Seitenzahl.
pw.Widget pdfFusszeile(Betrieb b, pw.Context ctx) {
  const s = pw.TextStyle(fontSize: 7.5, color: pdfGrau, lineSpacing: 1.2);
  pw.Widget spalte(List<String> zeilen) => pw.Expanded(
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [for (final z in zeilen.where((t) => t.trim().isNotEmpty)) pw.Text(z, style: s)],
        ),
      );
  return pw.Container(
    padding: const pw.EdgeInsets.only(top: 6),
    decoration: const pw.BoxDecoration(border: pw.Border(top: pw.BorderSide(color: pdfHellgrau))),
    child: pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        spalte([b.name, b.strasse, b.plzOrt]),
        spalte([if (b.telefon.isNotEmpty) 'Tel. ${b.telefon}', b.email]),
        spalte([
          if (b.bank.isNotEmpty) b.bank,
          if (b.iban.isNotEmpty) 'IBAN ${b.iban}',
          if (b.steuernummer.isNotEmpty) 'Steuernr. ${b.steuernummer}',
        ]),
        pw.Text('Seite ${ctx.pageNumber} von ${ctx.pagesCount}', style: s),
      ],
    ),
  );
}

/// Anschriftenfeld links (mit Absenderzeile) und Infokasten rechts.
pw.Widget pdfAnschriftUndInfo({
  required Betrieb betrieb,
  required List<String> anschrift,
  required List<(String, String)> info,
}) {
  return pw.Row(
    crossAxisAlignment: pw.CrossAxisAlignment.start,
    children: [
      pw.Expanded(
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(
              [betrieb.name, betrieb.strasse, betrieb.plzOrt].where((t) => t.isNotEmpty).join(' · '),
              style: const pw.TextStyle(fontSize: 7, color: pdfGrau, decoration: pw.TextDecoration.underline),
            ),
            pw.SizedBox(height: 8),
            for (final z in anschrift.where((t) => t.trim().isNotEmpty))
              pw.Text(z, style: const pw.TextStyle(fontSize: 11)),
          ],
        ),
      ),
      pw.SizedBox(width: 20),
      pw.Container(
        width: 170,
        padding: const pw.EdgeInsets.all(10),
        decoration: const pw.BoxDecoration(color: pdfZeile),
        child: pw.Column(
          children: [
            for (var i = 0; i < info.length; i++) pdfInfoZeile(info[i].$1, info[i].$2, fett: i == 0),
          ],
        ),
      ),
    ],
  );
}

pw.Widget pdfInfoZeile(String label, String wert, {bool fett = false}) => pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 1.5),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(label, style: const pw.TextStyle(fontSize: 9, color: pdfGrau)),
          pw.Text(wert, style: pw.TextStyle(fontSize: 9.5, fontWeight: fett ? pw.FontWeight.bold : null)),
        ],
      ),
    );

pw.Widget pdfTitel(String titel) =>
    pw.Text(titel, style: pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold, color: pdfNavy));

pw.Widget pdfAbschnitt(String titel) => pw.Padding(
      padding: const pw.EdgeInsets.only(top: 14, bottom: 6),
      child: pw.Text(titel.toUpperCase(),
          style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold, color: pdfNavy, letterSpacing: 0.8)),
    );
