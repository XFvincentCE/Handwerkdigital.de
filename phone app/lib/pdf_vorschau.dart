import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';

import 'angebot_editor.dart';
import 'angebot_pdf.dart';
import 'bericht_editor.dart';
import 'bericht_pdf.dart';
import 'daten.dart';

/// Zeigt ein fertiges PDF – mit Teilen, Drucken und Bearbeiten.
class PdfVorschauSeite extends StatelessWidget {
  const PdfVorschauSeite({
    super.key,
    required this.titel,
    required this.dateiname,
    required this.erstellen,
    this.bearbeiten,
  });

  final String titel;
  final String dateiname;
  final Future<Uint8List> Function(PdfPageFormat format) erstellen;
  final WidgetBuilder? bearbeiten;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(titel),
        actions: [
          if (bearbeiten != null)
            IconButton(
              tooltip: 'Bearbeiten',
              icon: const Icon(Icons.edit_outlined),
              onPressed: () => Navigator.of(context).pushReplacement(MaterialPageRoute(builder: bearbeiten!)),
            ),
        ],
      ),
      body: PdfPreview(
        build: erstellen,
        pdfFileName: dateiname,
        canChangePageFormat: false,
        canChangeOrientation: false,
        canDebug: false,
        allowPrinting: true,
        allowSharing: true,
        loadingWidget: const CircularProgressIndicator(),
        onError: (context, fehler) => Padding(
          padding: const EdgeInsets.all(24),
          child: Text('Die PDF-Vorschau konnte nicht angezeigt werden.\n\n$fehler', textAlign: TextAlign.center),
        ),
      ),
    );
  }
}

PdfVorschauSeite angebotVorschau(Angebot a, AppDaten daten) => PdfVorschauSeite(
      titel: 'Angebot ${a.nummer}',
      dateiname: dateiname(a),
      erstellen: (format) => angebotPdf(a, daten.betrieb, format: format),
      bearbeiten: (_) => AngebotEditorSeite(angebot: a, daten: daten),
    );

PdfVorschauSeite berichtVorschau(Arbeitsbericht r, AppDaten daten) => PdfVorschauSeite(
      titel: 'Bericht ${r.nummer}',
      dateiname: berichtDateiname(r),
      erstellen: (format) => berichtPdf(r, daten.betrieb, format: format),
      bearbeiten: (_) => BerichtEditorSeite(bericht: r, daten: daten),
    );
