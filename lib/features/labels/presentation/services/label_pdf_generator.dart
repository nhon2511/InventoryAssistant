import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:smart_wms/core/utils/barcode_parser.dart';
import 'package:smart_wms/features/labels/domain/entities/label_item.dart';

/// Generates print-ready vector PDF labels for products and warehouse locations.
///
/// Supports single standard labels, A4 multi-label sheets (with automatic
/// pagination), and 100 x 150 mm thermal label page dimensions.
class LabelPdfGenerator {
  const LabelPdfGenerator();

  static const PdfPageFormat standardSingleFormat = PdfPageFormat(
    105 * PdfPageFormat.mm,
    148 * PdfPageFormat.mm,
    marginAll: 8 * PdfPageFormat.mm,
  );

  static const PdfPageFormat thermal100x150Format = PdfPageFormat(
    100 * PdfPageFormat.mm,
    150 * PdfPageFormat.mm,
    marginAll: 6 * PdfPageFormat.mm,
  );

  static int calculatePageCount(
    List<BatchLabelEntry> entries, {
    required LabelPaperFormat paper,
    int columns = 2,
    int rows = 4,
  }) {
    final totalLabels = entries.fold<int>(0, (sum, e) => sum + e.copies);
    if (totalLabels <= 0) return 0;
    if (paper == LabelPaperFormat.a4Grid) {
      final perPage = columns * rows;
      return (totalLabels / perPage).ceil();
    }
    return totalLabels;
  }

  Future<Uint8List> generateSingleLabelPdf(
    LabelItem item, {
    required pw.Font font,
    LabelCodeMode mode = LabelCodeMode.both,
    LabelPaperFormat paper = LabelPaperFormat.standardSingle,
  }) {
    final effectivePaper = paper == LabelPaperFormat.a4Grid
        ? LabelPaperFormat.standardSingle
        : paper;
    return generateBatchLabelsPdf(
      [BatchLabelEntry(item: item)],
      font: font,
      mode: mode,
      paper: effectivePaper,
    );
  }

  Future<Uint8List> generateBatchLabelsPdf(
    List<BatchLabelEntry> entries, {
    required pw.Font font,
    LabelCodeMode mode = LabelCodeMode.both,
    LabelPaperFormat paper = LabelPaperFormat.a4Grid,
    int columns = 2,
    int rows = 4,
  }) async {
    if (entries.isEmpty) {
      throw const FormatException('Danh sách nhãn cần in đang trống.');
    }

    final expanded = <LabelItem>[];
    for (final entry in entries) {
      if (entry.copies < 1) {
        throw const FormatException('Số lượng bản in phải lớn hơn 0.');
      }
      final validation = BarcodeParser.validateQrPayload(entry.item.code);
      if (!validation.isValid) {
        throw FormatException(
          validation.errorMessage ?? 'Mã định danh không hợp lệ.',
        );
      }
      for (var i = 0; i < entry.copies; i++) {
        expanded.add(entry.item);
      }
    }

    final document = pw.Document(
      theme: pw.ThemeData.withFont(base: font, bold: font),
    );

    if (paper == LabelPaperFormat.a4Grid) {
      final pageFormat = PdfPageFormat.a4.copyWith(
        marginLeft: 10 * PdfPageFormat.mm,
        marginRight: 10 * PdfPageFormat.mm,
        marginTop: 10 * PdfPageFormat.mm,
        marginBottom: 10 * PdfPageFormat.mm,
      );
      const gap = 4 * PdfPageFormat.mm;
      final cellWidth =
          (pageFormat.availableWidth - gap * (columns - 1)) / columns;
      final cellHeight = (pageFormat.availableHeight - gap * (rows - 1)) / rows;
      final perPage = columns * rows;

      for (var offset = 0; offset < expanded.length; offset += perPage) {
        final end = (offset + perPage).clamp(0, expanded.length);
        final chunk = expanded.sublist(offset, end);

        document.addPage(
          pw.Page(
            pageFormat: pageFormat,
            build: (_) => pw.Column(
              children: [
                for (var r = 0; r < rows; r++) ...[
                  if (r > 0) pw.SizedBox(height: gap),
                  pw.Row(
                    children: [
                      for (var c = 0; c < columns; c++) ...[
                        if (c > 0) pw.SizedBox(width: gap),
                        if (r * columns + c < chunk.length)
                          pw.SizedBox(
                            width: cellWidth,
                            height: cellHeight,
                            child: _buildLabelCard(
                              chunk[r * columns + c],
                              mode: mode,
                              compact: true,
                            ),
                          )
                        else
                          pw.SizedBox(width: cellWidth, height: cellHeight),
                      ],
                    ],
                  ),
                ],
              ],
            ),
          ),
        );
      }
    } else {
      final pageFormat = paper == LabelPaperFormat.thermal100x150
          ? thermal100x150Format
          : standardSingleFormat;

      for (final item in expanded) {
        document.addPage(
          pw.Page(
            pageFormat: pageFormat,
            build: (_) => pw.Center(
              child: pw.SizedBox(
                width: pageFormat.availableWidth,
                height: pageFormat.availableHeight,
                child: _buildLabelCard(item, mode: mode, compact: false),
              ),
            ),
          ),
        );
      }
    }

    return document.save();
  }

  pw.Widget _buildLabelCard(
    LabelItem item, {
    required LabelCodeMode mode,
    required bool compact,
  }) {
    final code = item.code.trim();
    final symbology = BarcodeParser.resolveRenderSymbology(code);
    final barcode1d = switch (symbology) {
      LabelBarcodeSymbology.ean13 => pw.Barcode.ean13(),
      LabelBarcodeSymbology.ean8 => pw.Barcode.ean8(),
      LabelBarcodeSymbology.code128 => pw.Barcode.code128(),
      LabelBarcodeSymbology.unsupported => null,
    };

    final showQr = mode == LabelCodeMode.both || mode == LabelCodeMode.qrOnly;
    final showBarcode =
        mode == LabelCodeMode.both || mode == LabelCodeMode.barcodeOnly;

    final qrSize = compact
        ? (showBarcode ? 46.0 : 76.0)
        : (showBarcode ? 105.0 : 155.0);
    final barcodeHeight = compact ? 30.0 : 48.0;

    return pw.Container(
      padding: pw.EdgeInsets.all(compact ? 7 : 12),
      decoration: pw.BoxDecoration(
        color: PdfColors.white,
        border: pw.Border.all(color: PdfColors.grey600, width: 0.8),
        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4)),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text(
                    'Smart WMS',
                    style: pw.TextStyle(
                      fontSize: compact ? 8 : 11,
                      color: PdfColors.blue800,
                    ),
                  ),
                  pw.Container(
                    padding: const pw.EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 1.5,
                    ),
                    decoration: pw.BoxDecoration(
                      border: pw.Border.all(
                        color: PdfColors.grey500,
                        width: 0.5,
                      ),
                      borderRadius: const pw.BorderRadius.all(
                        pw.Radius.circular(2),
                      ),
                    ),
                    child: pw.Text(
                      item.entityType == LabelEntityType.product
                          ? 'SẢN PHẨM'
                          : 'VỊ TRÍ KHO',
                      style: pw.TextStyle(fontSize: compact ? 6.5 : 8.5),
                    ),
                  ),
                ],
              ),
              pw.SizedBox(height: compact ? 3 : 6),
              pw.Text(
                item.title,
                maxLines: 2,
                style: pw.TextStyle(
                  fontSize: compact ? 9.5 : 14,
                  color: PdfColors.black,
                ),
              ),
              pw.SizedBox(height: 2),
              pw.Text(
                item.subtitle,
                maxLines: compact ? 1 : 2,
                style: pw.TextStyle(
                  fontSize: compact ? 7.5 : 10,
                  color: PdfColors.grey700,
                ),
              ),
              if (!compact && item.secondaryLine != null) ...[
                pw.SizedBox(height: 2),
                pw.Text(
                  item.secondaryLine!,
                  maxLines: 2,
                  style: const pw.TextStyle(
                    fontSize: 9,
                    color: PdfColors.grey700,
                  ),
                ),
              ],
            ],
          ),
          pw.Column(
            children: [
              if (showQr)
                pw.Container(
                  padding: pw.EdgeInsets.all(compact ? 4 : 6),
                  color: PdfColors.white,
                  child: pw.BarcodeWidget(
                    barcode: pw.Barcode.qrCode(
                      errorCorrectLevel: pw.BarcodeQRCorrectionLevel.medium,
                    ),
                    data: code,
                    width: qrSize,
                    height: qrSize,
                    drawText: false,
                  ),
                ),
              if (showQr && showBarcode) pw.SizedBox(height: compact ? 4 : 8),
              if (showBarcode && barcode1d != null)
                pw.Container(
                  padding: pw.EdgeInsets.symmetric(
                    horizontal: compact ? 6 : 10,
                    vertical: compact ? 2 : 4,
                  ),
                  color: PdfColors.white,
                  child: pw.BarcodeWidget(
                    barcode: barcode1d,
                    data: code,
                    width: compact ? 165 : 210,
                    height: barcodeHeight,
                    drawText: false,
                  ),
                )
              else if (showBarcode && mode == LabelCodeMode.barcodeOnly)
                pw.Text(
                  'Mã không tương thích Barcode 1D',
                  style: pw.TextStyle(
                    fontSize: compact ? 7 : 9,
                    color: PdfColors.red700,
                  ),
                ),
              pw.SizedBox(height: compact ? 2 : 5),
              pw.Text(
                code,
                maxLines: 1,
                style: pw.TextStyle(
                  fontSize: compact ? 8.5 : 11.5,
                  color: PdfColors.black,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
