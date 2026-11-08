import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

import 'angebot_editor.dart';
import 'angebot_pdf.dart';
import 'daten.dart';

/// Zeigt das fertige Angebot als PDF – mit Teilen, Drucken und Bearbeiten.
class PdfVorschauSeite extends StatelessWidget {
  const PdfVorschauSeite({super.key, required this.angebot, required this.daten});

  final Angebot angebot;
  final AppDaten daten;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Angebot ${angebot.nummer}'),
        actions: [
          IconButton(
            tooltip: 'Bearbeiten',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => Navigator.of(context).pushReplacement(
              MaterialPageRoute(builder: (_) => AngebotEditorSeite(angebot: angebot, daten: daten)),
            ),
          ),
        ],
      ),
      body: PdfPreview(
        build: (format) => angebotPdf(angebot, daten.betrieb, format: format),
        pdfFileName: dateiname(angebot),
        canChangePageFormat: false,
        canChangeOrientation: false,
        canDebug: false,
        allowPrinting: true,
        allowSharing: true,
        loadingWidget: const CircularProgressIndicator(),
        onError: (context, fehler) => Padding(
          padding: const EdgeInsets.all(24),
          child: Text('Die PDF-Vorschau konnte nicht angezeigt werden.\n\n$fehler',
              textAlign: TextAlign.center),
        ),
      ),
    );
  }
}
