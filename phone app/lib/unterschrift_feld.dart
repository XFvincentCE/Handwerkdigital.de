import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

// ------------------------------------------------------------
// Unterschriftsfeld: Der Kunde unterschreibt mit dem Finger
// (oder der Maus). Die Unterschrift wird als PNG gespeichert.
// ------------------------------------------------------------

class UnterschriftController extends ChangeNotifier {
  final List<List<Offset>> _striche = [];
  Size _groesse = Size.zero;

  bool get leer => _striche.isEmpty;

  void _beginnen(Offset p) {
    _striche.add([p]);
    notifyListeners();
  }

  void _ziehen(Offset p) {
    if (_striche.isEmpty) return;
    _striche.last.add(p);
    notifyListeners();
  }

  void loeschen() {
    _striche.clear();
    notifyListeners();
  }

  /// Unterschrift als PNG (transparenter Hintergrund), auf die Unterschrift
  /// selbst zugeschnitten – oder null, wenn nichts gezeichnet wurde.
  Future<Uint8List?> alsPng() async {
    if (leer || _groesse.isEmpty) return null;
    final punkte = _striche.expand((s) => s);
    final rahmen = Rect.fromLTRB(
      punkte.map((p) => p.dx).reduce((a, b) => a < b ? a : b),
      punkte.map((p) => p.dy).reduce((a, b) => a < b ? a : b),
      punkte.map((p) => p.dx).reduce((a, b) => a > b ? a : b),
      punkte.map((p) => p.dy).reduce((a, b) => a > b ? a : b),
    ).inflate(4); // Platz für die Strichdicke

    const faktor = 2.0; // doppelte Auflösung für ein scharfes PDF
    final rec = ui.PictureRecorder();
    final canvas = Canvas(rec)
      ..scale(faktor)
      ..translate(-rahmen.left, -rahmen.top);
    _malen(canvas, _striche);
    final bild = await rec
        .endRecording()
        .toImage((rahmen.width * faktor).ceil(), (rahmen.height * faktor).ceil());
    final daten = await bild.toByteData(format: ui.ImageByteFormat.png);
    return daten?.buffer.asUint8List();
  }
}

void _malen(Canvas canvas, List<List<Offset>> striche) {
  final stift = Paint()
    ..color = const Color(0xFF14213D)
    ..strokeWidth = 2.6
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..style = PaintingStyle.stroke;
  for (final strich in striche) {
    if (strich.length == 1) {
      canvas.drawCircle(strich.first, 1.4, stift..style = PaintingStyle.fill);
      stift.style = PaintingStyle.stroke;
      continue;
    }
    final pfad = Path()..moveTo(strich.first.dx, strich.first.dy);
    for (final p in strich.skip(1)) {
      pfad.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(pfad, stift);
  }
}

class UnterschriftFeld extends StatelessWidget {
  const UnterschriftFeld({super.key, required this.controller, this.hoehe = 180});

  final UnterschriftController controller;
  final double hoehe;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: hoehe,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFCCD2DC), width: 1.5),
      ),
      clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(
        builder: (context, box) {
          controller._groesse = Size(box.maxWidth, box.maxHeight);
          // EagerGestureRecognizer: Beim Unterschreiben scrollt die Seite nicht mit.
          return RawGestureDetector(
            gestures: {
              EagerGestureRecognizer: GestureRecognizerFactoryWithHandlers<EagerGestureRecognizer>(
                EagerGestureRecognizer.new,
                (_) {},
              ),
            },
            child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: (e) => controller._beginnen(e.localPosition),
              onPointerMove: (e) => controller._ziehen(Offset(
                e.localPosition.dx.clamp(0, box.maxWidth),
                e.localPosition.dy.clamp(0, box.maxHeight),
              )),
              child: ListenableBuilder(
                listenable: controller,
                builder: (context, _) => Stack(
                  children: [
                    // Unterschriftslinie mit „x“
                    Positioned(
                      left: 20,
                      right: 20,
                      bottom: 38,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          const Text('✕', style: TextStyle(color: Colors.black38, fontSize: 16)),
                          const SizedBox(width: 6),
                          Expanded(child: Container(height: 1, color: Colors.black26)),
                        ],
                      ),
                    ),
                    if (controller.leer)
                      const Center(
                        child: Padding(
                          padding: EdgeInsets.only(bottom: 30),
                          child: Text('Hier mit dem Finger unterschreiben',
                              style: TextStyle(color: Colors.black38)),
                        ),
                      ),
                    Positioned.fill(child: CustomPaint(painter: _UnterschriftMaler(controller))),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}






class _UnterschriftMaler extends CustomPainter {
  _UnterschriftMaler(this.c) : super(repaint: c);

  final UnterschriftController c;

  @override
  void paint(Canvas canvas, Size size) => _malen(canvas, c._striche);

  @override
  bool shouldRepaint(covariant _UnterschriftMaler old) => true;
}
