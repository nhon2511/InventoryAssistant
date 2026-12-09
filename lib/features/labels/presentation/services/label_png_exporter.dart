import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:barcode/barcode.dart';
import 'package:flutter/rendering.dart';
import 'package:smart_wms/core/utils/barcode_parser.dart';
import 'package:smart_wms/core/widgets/barcode_canvas_painter.dart';
import 'package:smart_wms/features/labels/domain/entities/label_item.dart';

/// Generates crisp, high-resolution PNG bytes for QR codes and 1D barcodes
/// completely offline without external services.
class LabelPngExporter {
  const LabelPngExporter();

  /// Renders a QR code PNG with pure black modules on white background and
  /// preserves the surrounding quiet zone.
  Future<Uint8List> renderQrPng(
    String data, {
    int sizePx = 600,
    int quietZonePx = 48,
    String? caption,
  }) async {
    final validation = BarcodeParser.validateQrPayload(data);
    if (!validation.isValid) {
      throw FormatException(validation.errorMessage ?? 'Mã QR không hợp lệ.');
    }

    final qrBarcode = Barcode.qrCode(
      errorCorrectLevel: BarcodeQRCorrectionLevel.medium,
    );
    if (!qrBarcode.isValid(validation.value)) {
      throw const FormatException('Không thể mã hóa nội dung vào QR Code.');
    }

    final hasCaption = caption != null && caption.trim().isNotEmpty;
    final captionHeight = hasCaption ? 56 : 0;
    final totalHeight = sizePx + captionHeight;

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final qrSize = Size.square(sizePx.toDouble());

    if (hasCaption) {
      canvas.drawRect(
        Rect.fromLTWH(0, 0, sizePx.toDouble(), totalHeight.toDouble()),
        Paint()..color = const Color(0xFFFFFFFF),
      );
    }

    paintBarcodeToCanvas(
      canvas,
      qrSize,
      barcode: qrBarcode,
      data: validation.value,
      quietZone: quietZonePx.toDouble(),
    );

    if (hasCaption) {
      _drawCaption(
        canvas,
        caption.trim(),
        width: sizePx.toDouble(),
        top: sizePx.toDouble() + 4,
      );
    }

    return _finishPng(recorder, width: sizePx, height: totalHeight);
  }

  /// Renders a validated 1D barcode PNG (EAN-13, EAN-8, or Code 128).
  Future<Uint8List> renderBarcodePng(
    String data, {
    int widthPx = 800,
    int heightPx = 320,
    int quietZonePx = 36,
    bool showCaption = true,
    LabelBarcodeSymbology? forcedSymbology,
  }) async {
    final trimmed = data.trim();
    if (trimmed.isEmpty) {
      throw const FormatException('Mã vạch không được để trống.');
    }

    final symbology =
        forcedSymbology ?? BarcodeParser.resolveRenderSymbology(trimmed);
    final barcode = switch (symbology) {
      LabelBarcodeSymbology.ean13 =>
        BarcodeParser.isValidEan13(trimmed) ? Barcode.ean13() : null,
      LabelBarcodeSymbology.ean8 =>
        BarcodeParser.isValidEan8(trimmed) ? Barcode.ean8() : null,
      LabelBarcodeSymbology.code128 =>
        BarcodeParser.canEncodeCode128(trimmed) ? Barcode.code128() : null,
      LabelBarcodeSymbology.unsupported => null,
    };

    if (barcode == null || !barcode.isValid(trimmed)) {
      throw const FormatException(
        'Mã không hợp lệ cho định dạng Barcode 1D đã chọn.',
      );
    }

    final captionHeight = showCaption ? 52 : 0;
    final barHeight = heightPx - captionHeight;

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)
      ..drawRect(
        Rect.fromLTWH(0, 0, widthPx.toDouble(), heightPx.toDouble()),
        Paint()..color = const Color(0xFFFFFFFF),
      );

    paintBarcodeToCanvas(
      canvas,
      Size(widthPx.toDouble(), barHeight.toDouble()),
      barcode: barcode,
      data: trimmed,
      quietZone: quietZonePx.toDouble(),
    );

    if (showCaption) {
      _drawCaption(
        canvas,
        trimmed,
        width: widthPx.toDouble(),
        top: barHeight.toDouble() + 4,
      );
    }

    return _finishPng(recorder, width: widthPx, height: heightPx);
  }

  static String buildFilename({required LabelItem item, required bool isQr}) {
    final kind = isQr ? 'qr' : 'barcode';
    return '${kind}_${item.fileSlug}.png';
  }

  static void _drawCaption(
    Canvas canvas,
    String text, {
    required double width,
    required double top,
  }) {
    final builder =
        ui.ParagraphBuilder(
            ui.ParagraphStyle(
              textAlign: TextAlign.center,
              maxLines: 1,
              ellipsis: '...',
              fontSize: 28,
            ),
          )
          ..pushStyle(
            ui.TextStyle(
              color: const Color(0xFF000000),
              fontWeight: ui.FontWeight.w600,
            ),
          )
          ..addText(text);
    final paragraph = builder.build()
      ..layout(ui.ParagraphConstraints(width: width - 32));
    canvas.drawParagraph(paragraph, Offset(16, top));
  }

  Future<Uint8List> _finishPng(
    ui.PictureRecorder recorder, {
    required int width,
    required int height,
  }) async {
    final picture = recorder.endRecording();
    final image = await picture.toImage(width, height);
    try {
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      if (bytes == null) {
        throw const FormatException('Không thể xuất ảnh PNG.');
      }
      return bytes.buffer.asUint8List();
    } finally {
      image.dispose();
    }
  }
}
