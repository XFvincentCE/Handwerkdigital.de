import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'daten.dart';

// ------------------------------------------------------------
// Erstellt aus einem Angebot ein DIN-A4-PDF mit Briefkopf,
// Positionstabelle, Summen und Fußzeile.
// ------------------------------------------------------------

const _navy = PdfColor.fromInt(0xFF23406E);
const _grau = PdfColor.fromInt(0xFF6B7280);
const _hellgrau = PdfColor.fromInt(0xFFE5E7EB);
const _zeile = PdfColor.fromInt(0xFFF5F7FA);

pw.Font? _regular;
pw.Font? _bold;

Future<void> _schriftenLaden() async {
  _regular ??= pw.Font.ttf(await rootBundle.load('assets/fonts/SourceSans3-Regular.ttf'));
  _bold ??= pw.Font.ttf(await rootBundle.load('assets/fonts/SourceSans3-Bold.ttf'));
}

String dateiname(Angebot a) {
  final kunde = a.kundeName.replaceAll(RegExp(r'[^A-Za-z0-9ÄÖÜäöüß]+'), '_');
  return 'Angebot_${a.nummer}${kunde.isEmpty ? '' : '_$kunde'}.pdf';
}

Future<Uint8List> angebotPdf(Angebot a, Betrieb b, {PdfPageFormat format = PdfPageFormat.a4}) async {
  await _schriftenLaden();

  final doc = pw.Document(
    title: 'Angebot ${a.nummer}',
    author: b.name,
    creator: 'handwerkdigital. KI-Büro',
    theme: pw.ThemeData.withFont(base: _regular!, bold: _bold!),
  );

  const klein = pw.TextStyle(fontSize: 8, color: _grau);
  const normal = pw.TextStyle(fontSize: 10.5, lineSpacing: 2);

  doc.addPage(
    pw.MultiPage(
      pageFormat: format,
      margin: const pw.EdgeInsets.fromLTRB(56, 44, 48, 40),
      header: (ctx) => ctx.pageNumber == 1 ? _briefkopf(b) : _folgeKopf(a, b),
      footer: (ctx) => _fusszeile(b, ctx),
      build: (ctx) => [
        // Anschrift links, Angebotsdaten rechts
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Expanded(
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    [b.name, b.strasse, b.plzOrt].where((t) => t.isNotEmpty).join(' · '),
                    style: const pw.TextStyle(fontSize: 7, color: _grau, decoration: pw.TextDecoration.underline),
                  ),
                  pw.SizedBox(height: 8),
                  for (final z in [a.kundeName, a.kundeStrasse, a.kundePlzOrt].where((t) => t.trim().isNotEmpty))
                    pw.Text(z, style: const pw.TextStyle(fontSize: 11)),
                ],
              ),
            ),
            pw.SizedBox(width: 20),
            pw.Container(
              width: 170,
              padding: const pw.EdgeInsets.all(10),
              decoration: const pw.BoxDecoration(color: _zeile),
              child: pw.Column(
                children: [
                  _infoZeile('Angebot-Nr.', a.nummer, fett: true),
                  _infoZeile('Datum', datumLang(a.datum)),
                  _infoZeile('Gültig bis', datumLang(a.gueltigBis)),
                ],
              ),
            ),
          ],
        ),
        pw.SizedBox(height: 36),

        // Titel und Betreff
        pw.Text('Angebot', style: pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold, color: _navy)),
        if (a.betreff.trim().isNotEmpty)
          pw.Padding(
            padding: const pw.EdgeInsets.only(top: 2),
            child: pw.Text('Betreff: ${a.betreff}', style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold)),
          ),
        pw.SizedBox(height: 16),
        if (a.einleitung.trim().isNotEmpty) pw.Text(a.einleitung, style: normal),
        pw.SizedBox(height: 14),

        // Positionstabelle
        pw.TableHelper.fromTextArray(
          headers: ['Pos.', 'Beschreibung', 'Menge', 'Einheit', 'Einzelpreis', 'Gesamt'],
          data: [
            for (var i = 0; i < a.positionen.length; i++)
              [
                '${i + 1}',
                a.positionen[i].beschreibung,
                zahl(a.positionen[i].menge),
                a.positionen[i].einheit,
                euro(a.positionen[i].einzelpreis),
                euro(a.positionen[i].gesamt),
              ],
          ],
          border: null,
          headerStyle: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold, color: PdfColors.white),
          headerDecoration: const pw.BoxDecoration(color: _navy),
          headerAlignments: {
            0: pw.Alignment.centerLeft,
            1: pw.Alignment.centerLeft,
            2: pw.Alignment.centerRight,
            3: pw.Alignment.centerLeft,
            4: pw.Alignment.centerRight,
            5: pw.Alignment.centerRight,
          },
          cellStyle: const pw.TextStyle(fontSize: 9.5),
          cellPadding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 6),
          cellAlignments: {
            0: pw.Alignment.topLeft,
            1: pw.Alignment.topLeft,
            2: pw.Alignment.topRight,
            3: pw.Alignment.topLeft,
            4: pw.Alignment.topRight,
            5: pw.Alignment.topRight,
          },
          columnWidths: {
            0: const pw.FixedColumnWidth(28),
            1: const pw.FlexColumnWidth(),
            2: const pw.FixedColumnWidth(40),
            3: const pw.FixedColumnWidth(40),
            4: const pw.FixedColumnWidth(66),
            5: const pw.FixedColumnWidth(70),
          },
          oddRowDecoration: const pw.BoxDecoration(color: _zeile),
        ),
        pw.SizedBox(height: 10),

        // Summen
        pw.Align(
          alignment: pw.Alignment.centerRight,
          child: pw.SizedBox(
            width: 230,
            child: pw.Column(
              children: [
                if (!b.kleinunternehmer) ...[
                  _summenZeile('Summe netto', euro(a.netto)),
                  _summenZeile('zzgl. ${(mwstSatz * 100).round()} % MwSt.', euro(a.mwst(b))),
                ],
                pw.Container(
                  margin: const pw.EdgeInsets.only(top: 4),
                  padding: const pw.EdgeInsets.symmetric(vertical: 6, horizontal: 6),
                  decoration: const pw.BoxDecoration(
                    border: pw.Border(top: pw.BorderSide(color: _navy, width: 1.5)),
                  ),
                  child: pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                    children: [
                      pw.Text('Gesamtbetrag', style: pw.TextStyle(fontSize: 11.5, fontWeight: pw.FontWeight.bold)),
                      pw.Text(euro(a.brutto(b)),
                          style: pw.TextStyle(fontSize: 11.5, fontWeight: pw.FontWeight.bold, color: _navy)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        if (b.kleinunternehmer)
          pw.Padding(
            padding: const pw.EdgeInsets.only(top: 6),
            child: pw.Text('Gemäß § 19 UStG wird keine Umsatzsteuer berechnet.', style: klein),
          ),
        pw.SizedBox(height: 22),

        // Schlusstext und Gruß
        if (a.schluss.trim().isNotEmpty) pw.Text(a.schluss, style: normal),
        pw.SizedBox(height: 18),
        pw.Text('Mit freundlichen Grüßen', style: normal),
        pw.SizedBox(height: 26),
        if (b.inhaber.isNotEmpty) pw.Text(b.inhaber, style: normal),
        pw.Text(b.name, style: normal),
      ],
    ),
  );

  return doc.save();
}

pw.Widget _briefkopf(Betrieb b) {
  const kontakt = pw.TextStyle(fontSize: 8.5, color: _grau, lineSpacing: 1.5);
  return pw.Container(
    margin: const pw.EdgeInsets.only(bottom: 28),
    padding: const pw.EdgeInsets.only(bottom: 10),
    decoration: const pw.BoxDecoration(
      border: pw.Border(bottom: pw.BorderSide(color: _navy, width: 2)),
    ),
    child: pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.end,
      children: [
        pw.Expanded(
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(b.name, style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold, color: _navy)),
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

pw.Widget _folgeKopf(Angebot a, Betrieb b) => pw.Container(
      margin: const pw.EdgeInsets.only(bottom: 16),
      padding: const pw.EdgeInsets.only(bottom: 4),
      decoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: _hellgrau))),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(b.name, style: const pw.TextStyle(fontSize: 9, color: _grau)),
          pw.Text('Angebot ${a.nummer}', style: const pw.TextStyle(fontSize: 9, color: _grau)),
        ],
      ),
    );

pw.Widget _fusszeile(Betrieb b, pw.Context ctx) {
  const s = pw.TextStyle(fontSize: 7.5, color: _grau, lineSpacing: 1.2);
  pw.Widget spalte(List<String> zeilen) => pw.Expanded(
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [for (final z in zeilen.where((t) => t.trim().isNotEmpty)) pw.Text(z, style: s)],
        ),
      );
  return pw.Container(
    padding: const pw.EdgeInsets.only(top: 6),
    decoration: const pw.BoxDecoration(border: pw.Border(top: pw.BorderSide(color: _hellgrau))),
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

pw.Widget _infoZeile(String label, String wert, {bool fett = false}) => pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 1.5),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(label, style: const pw.TextStyle(fontSize: 9, color: _grau)),
          pw.Text(wert, style: pw.TextStyle(fontSize: 9.5, fontWeight: fett ? pw.FontWeight.bold : null)),
        ],
      ),
    );

pw.Widget _summenZeile(String label, String wert) => pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 2, horizontal: 6),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(label, style: const pw.TextStyle(fontSize: 10)),
          pw.Text(wert, style: const pw.TextStyle(fontSize: 10)),
        ],
      ),
    );
