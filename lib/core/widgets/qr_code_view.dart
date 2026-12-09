import 'package:barcode/barcode.dart';
import 'package:flutter/material.dart';
import 'package:smart_wms/core/utils/barcode_parser.dart';
import 'package:smart_wms/core/widgets/barcode_canvas_painter.dart';

/// Renders a high-contrast scannable QR Code with a white quiet zone.
class QrCodeView extends StatelessWidget {
  const QrCodeView({
    required this.data,
    super.key,
    this.size = 180,
    this.quietZone = 16,
    this.semanticsLabel,
  });

  final String data;
  final double size;
  final double quietZone;
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final validation = BarcodeParser.validateQrPayload(data);
    final qrBarcode = Barcode.qrCode(
      errorCorrectLevel: BarcodeQRCorrectionLevel.medium,
    );

    if (!validation.isValid || !qrBarcode.isValid(validation.value)) {
      return Container(
        width: size,
        height: size,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: Theme.of(context).colorScheme.error.withValues(alpha: 0.5),
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.qr_code_2,
              size: 32,
              color: Theme.of(context).colorScheme.error,
            ),
            const SizedBox(height: 8),
            Text(
              validation.errorMessage ?? 'Mã QR không hợp lệ hoặc đang trống.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: Theme.of(context).colorScheme.error),
            ),
          ],
        ),
      );
    }

    return Semantics(
      label: semanticsLabel ?? 'Mã QR ${validation.value}',
      image: true,
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: Theme.of(context).colorScheme.outlineVariant,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: CustomPaint(
          size: Size.square(size),
          painter: BarcodeCanvasPainter(
            barcode: qrBarcode,
            data: validation.value,
            quietZone: quietZone,
          ),
        ),
      ),
    );
  }
}
