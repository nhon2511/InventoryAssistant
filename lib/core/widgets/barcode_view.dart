import 'package:barcode/barcode.dart';
import 'package:flutter/material.dart';
import 'package:smart_wms/core/utils/barcode_parser.dart';
import 'package:smart_wms/core/widgets/barcode_canvas_painter.dart';

/// Renders a validated 1D barcode (Code 128, EAN-13, or EAN-8).
///
/// Refuses to render invalid EAN checksums or unsupported characters rather
/// than drawing a misleading placeholder barcode.
class BarcodeView extends StatelessWidget {
  const BarcodeView({
    required this.data,
    super.key,
    this.width = 260,
    this.height = 88,
    this.quietZone = 12,
    this.showText = true,
    this.forcedSymbology,
  });

  final String data;
  final double width;
  final double height;
  final double quietZone;
  final bool showText;
  final LabelBarcodeSymbology? forcedSymbology;

  @override
  Widget build(BuildContext context) {
    final trimmed = data.trim();
    final symbology =
        forcedSymbology ?? BarcodeParser.resolveRenderSymbology(trimmed);
    final barcode = _resolveBarcode(trimmed, symbology);

    if (barcode == null || !barcode.isValid(trimmed)) {
      return Container(
        width: width,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: Theme.of(context).colorScheme.outlineVariant,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.warning_amber_rounded,
              size: 20,
              color: Theme.of(context).colorScheme.error,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Mã không tương thích định dạng Barcode 1D. Hãy dùng mã QR.',
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: Theme.of(context).colorScheme.error),
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      width: width,
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CustomPaint(
            size: Size(width - 16, height),
            painter: BarcodeCanvasPainter(
              barcode: barcode,
              data: trimmed,
              quietZone: quietZone,
            ),
          ),
          if (showText) ...[
            const SizedBox(height: 4),
            Text(
              trimmed,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Colors.black87,
                fontFamily: 'monospace',
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ],
      ),
    );
  }

  static Barcode? _resolveBarcode(
    String value,
    LabelBarcodeSymbology symbology,
  ) {
    switch (symbology) {
      case LabelBarcodeSymbology.ean13:
        if (!BarcodeParser.isValidEan13(value)) return null;
        return Barcode.ean13();
      case LabelBarcodeSymbology.ean8:
        if (!BarcodeParser.isValidEan8(value)) return null;
        return Barcode.ean8();
      case LabelBarcodeSymbology.code128:
        if (!BarcodeParser.canEncodeCode128(value)) return null;
        return Barcode.code128();
      case LabelBarcodeSymbology.unsupported:
        return null;
    }
  }
}
