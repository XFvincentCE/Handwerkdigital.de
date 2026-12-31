import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'daten.dart';
import 'pdf_basis.dart';

// ------------------------------------------------------------
// Erstellt aus einem Angebot ein DIN-A4-PDF mit Briefkopf,
// Positionstabelle, Summen und Fußzeile.
// ------------------------------------------------------------

String dateiname(Angebot a) {
  final kunde = dateinameTeil(a.kundeName);
  return 'Angebot_${a.nummer}${kunde.isEmpty ? '' : '_$kunde'}.pdf';
}

Future<Uint8List> angebotPdf(Angebot a, Betrieb b, {PdfPageFormat format = PdfPageFormat.a4}) async {
  final doc = await pdfDokument(titel: 'Angebot ${a.nummer}', betrieb: b);

  doc.addPage(
    pw.MultiPage(
      pageFormat: format,
      margin: pdfRand,
      header: (ctx) => ctx.pageNumber == 1 ? pdfBriefkopf(b) : pdfFolgeKopf(b, 'Angebot ${a.nummer}'),
      footer: (ctx) => pdfFusszeile(b, ctx),
      build: (ctx) => [
        pdfAnschriftUndInfo(
          betrieb: b,
          anschrift: [a.kundeName, a.kundeStrasse, a.kundePlzOrt],
          info: [
            ('Angebot-Nr.', a.nummer),
            ('Datum', datumLang(a.datum)),
            ('Gültig bis', datumLang(a.gueltigBis)),
          ],
        ),
        pw.SizedBox(height: 36),

        // Titel und Betreff
        pdfTitel('Angebot'),
        if (a.betreff.trim().isNotEmpty)
          pw.Padding(
            padding: const pw.EdgeInsets.only(top: 2),
            child: pw.Text('Betreff: ${a.betreff}', style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold)),
          ),
        pw.SizedBox(height: 16),
        if (a.einleitung.trim().isNotEmpty) pw.Text(a.einleitung, style: pdfNormal),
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
          headerDecoration: const pw.BoxDecoration(color: pdfNavy),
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
          oddRowDecoration: const pw.BoxDecoration(color: pdfZeile),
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
                    border: pw.Border(top: pw.BorderSide(color: pdfNavy, width: 1.5)),
                  ),
                  child: pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                    children: [
                      pw.Text('Gesamtbetrag', style: pw.TextStyle(fontSize: 11.5, fontWeight: pw.FontWeight.bold)),
                      pw.Text(euro(a.brutto(b)),
                          style: pw.TextStyle(fontSize: 11.5, fontWeight: pw.FontWeight.bold, color: pdfNavy)),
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
            child: pw.Text('Gemäß § 19 UStG wird keine Umsatzsteuer berechnet.', style: pdfKlein),
          ),
        pw.SizedBox(height: 22),

        // Schlusstext und Gruß
        if (a.schluss.trim().isNotEmpty) pw.Text(a.schluss, style: pdfNormal),
        pw.SizedBox(height: 18),
        pw.Text('Mit freundlichen Grüßen', style: pdfNormal),
        pw.SizedBox(height: 26),
        if (b.inhaber.isNotEmpty) pw.Text(b.inhaber, style: pdfNormal),
        pw.Text(b.name, style: pdfNormal),
      ],
    ),
  );

  return doc.save();
}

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
