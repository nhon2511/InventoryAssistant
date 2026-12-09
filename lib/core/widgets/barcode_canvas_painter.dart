import 'package:barcode/barcode.dart';
import 'package:flutter/rendering.dart';

/// Paints [barcode] for [data] onto [canvas] inside [size] with a crisp
/// black-on-white contrast and [quietZone] padding on all sides.
void paintBarcodeToCanvas(
  Canvas canvas,
  Size size, {
  required Barcode barcode,
  required String data,
  double quietZone = 16,
  bool drawText = false,
}) {
  final backgroundPaint = Paint()
    ..color = const Color(0xFFFFFFFF)
    ..style = PaintingStyle.fill;
  canvas.drawRect(Offset.zero & size, backgroundPaint);

  final innerWidth = (size.width - quietZone * 2).clamp(1.0, size.width);
  final innerHeight = (size.height - quietZone * 2).clamp(1.0, size.height);

  final elements = barcode.make(
    data,
    width: innerWidth,
    height: innerHeight,
    drawText: drawText,
  );

  final barPaint = Paint()
    ..color = const Color(0xFF000000)
    ..style = PaintingStyle.fill
    ..isAntiAlias = false;

  for (final element in elements) {
    if (element is BarcodeBar && element.black) {
      canvas.drawRect(
        Rect.fromLTWH(
          quietZone + element.left,
          quietZone + element.top,
          element.width,
          element.height,
        ),
        barPaint,
      );
    }
  }
}

/// Shared [CustomPainter] rendering any [Barcode] onto a Flutter canvas.
class BarcodeCanvasPainter extends CustomPainter {
  const BarcodeCanvasPainter({
    required this.barcode,
    required this.data,
    this.quietZone = 16,
  });

  final Barcode barcode;
  final String data;
  final double quietZone;

  @override
  void paint(Canvas canvas, Size size) {
    paintBarcodeToCanvas(
      canvas,
      size,
      barcode: barcode,
      data: data,
      quietZone: quietZone,
    );
  }

  @override
  bool shouldRepaint(covariant BarcodeCanvasPainter oldDelegate) =>
      oldDelegate.data != data ||
      oldDelegate.quietZone != quietZone ||
      oldDelegate.barcode.name != barcode.name;
}
