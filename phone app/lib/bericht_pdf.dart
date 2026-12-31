import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'daten.dart';
import 'pdf_basis.dart';

// ------------------------------------------------------------
// Arbeitsbericht als DIN-A4-PDF – mit Unterschrift des Kunden.
// ------------------------------------------------------------

String berichtDateiname(Arbeitsbericht r) {
  final kunde = dateinameTeil(r.kundeName);
  return 'Arbeitsbericht_${r.nummer}${kunde.isEmpty ? '' : '_$kunde'}.pdf';
}

String stundenText(double s) => '${s.toStringAsFixed(1).replaceAll('.', ',')} Std.';

Future<Uint8List> berichtPdf(Arbeitsbericht r, Betrieb b, {PdfPageFormat format = PdfPageFormat.a4}) async {
  final doc = await pdfDokument(titel: 'Arbeitsbericht ${r.nummer}', betrieb: b);
  final taetigkeiten = r.taetigkeiten.split('\n').map((t) => t.trim()).where((t) => t.isNotEmpty).toList();
  final material = r.material.map((m) => m.trim()).where((m) => m.isNotEmpty).toList();

  doc.addPage(
    pw.MultiPage(
      pageFormat: format,
      margin: pdfRand,
      header: (ctx) => ctx.pageNumber == 1 ? pdfBriefkopf(b) : pdfFolgeKopf(b, 'Arbeitsbericht ${r.nummer}'),
      footer: (ctx) => pdfFusszeile(b, ctx),
      build: (ctx) => [
        pdfAnschriftUndInfo(
          betrieb: b,
          anschrift: [r.kundeName, r.kundeStrasse, r.kundePlzOrt],
          info: [
            ('Bericht-Nr.', r.nummer),
            ('Datum', datumLang(r.datum)),
            ('Arbeitszeit', stundenText(r.stunden)),
          ],
        ),
        pw.SizedBox(height: 32),
        pdfTitel('Arbeitsbericht'),
        if (r.einsatzort.trim().isNotEmpty)
          pw.Padding(
            padding: const pw.EdgeInsets.only(top: 2),
            child: pw.Text('Einsatzort: ${r.einsatzort}',
                style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold)),
          ),
        pw.SizedBox(height: 6),

        // Ausgeführte Arbeiten
        pdfAbschnitt('Ausgeführte Arbeiten'),
        if (taetigkeiten.isEmpty) pw.Text('–', style: pdfNormal),
        for (final t in taetigkeiten)
          pw.Bullet(text: t, style: pdfNormal, bulletColor: pdfNavy, bulletSize: 3.5, bulletMargin: const pw.EdgeInsets.only(top: 6, right: 8)),

        // Material
        pdfAbschnitt('Verwendetes Material'),
        if (material.isEmpty)
          pw.Text('Kein Material verbraucht.', style: pdfNormal)
        else
          pw.TableHelper.fromTextArray(
            headers: ['Pos.', 'Material'],
            data: [for (var i = 0; i < material.length; i++) ['${i + 1}', material[i]]],
            border: null,
            headerStyle: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold, color: PdfColors.white),
            headerDecoration: const pw.BoxDecoration(color: pdfNavy),
            headerAlignment: pw.Alignment.centerLeft,
            cellStyle: const pw.TextStyle(fontSize: 9.5),
            cellPadding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 5),
            cellAlignment: pw.Alignment.topLeft,
            columnWidths: {0: const pw.FixedColumnWidth(28), 1: const pw.FlexColumnWidth()},
            oddRowDecoration: const pw.BoxDecoration(color: pdfZeile),
          ),

        // Arbeitszeit
        pdfAbschnitt('Arbeitszeit'),
        pw.Text(stundenText(r.stunden), style: pdfNormal),

        if (r.bemerkung.trim().isNotEmpty) ...[
          pdfAbschnitt('Bemerkung'),
          pw.Text(r.bemerkung, style: pdfNormal),
        ],

        // Bestätigung mit Unterschrift
        pw.SizedBox(height: 26),
        pw.Text(
          'Der Auftraggeber bestätigt, dass die oben aufgeführten Arbeiten ausgeführt wurden.',
          style: pdfNormal,
        ),
        pw.SizedBox(height: 18),
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.end,
          children: [
            pw.Expanded(
              child: _unterschriftLinie(
                oben: pw.Text(datumLang(r.unterschriftZeit ?? r.datum), style: pdfNormal),
                unten: 'Datum',
              ),
            ),
            pw.SizedBox(width: 40),
            pw.Expanded(
              flex: 2,
              child: _unterschriftLinie(
                oben: r.unterschrieben
                    ? pw.Image(pw.MemoryImage(r.unterschrift!), height: 52, fit: pw.BoxFit.contain,
                        alignment: pw.Alignment.bottomLeft)
                    : pw.SizedBox(height: 52),
                unten: 'Unterschrift Auftraggeber'
                    '${r.unterschriftName.trim().isEmpty ? '' : ' (${r.unterschriftName.trim()})'}',
              ),
            ),
          ],
        ),
      ],
    ),
  );

  return doc.save();
}

pw.Widget _unterschriftLinie({required pw.Widget oben, required String unten}) => pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        oben,
        pw.Container(
          margin: const pw.EdgeInsets.only(top: 2, bottom: 3),
          height: 0.8,
          color: PdfColors.grey700,
        ),
        pw.Text(unten, style: pdfKlein),
      ],
    );
