import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:smart_wms/core/utils/barcode_parser.dart';
import 'package:smart_wms/features/labels/domain/entities/label_item.dart';
import 'package:smart_wms/features/labels/presentation/services/label_file_saver.dart';
import 'package:smart_wms/features/labels/presentation/services/label_pdf_generator.dart';
import 'package:smart_wms/features/labels/presentation/services/label_png_exporter.dart';

typedef LabelFontLoader = Future<pw.Font> Function();
typedef LabelLayoutPrinter = Future<bool> Function({
  required LayoutCallback onLayout,
  required String name,
  required PdfPageFormat format,
});
typedef LabelPdfSharer = Future<bool> Function({
  required Uint8List bytes,
  required String filename,
});
typedef LabelFileSaverFn = Future<void> Function({
  required Uint8List bytes,
  required String filename,
  required String mimeType,
});

class LabelPrintException implements Exception {
  const LabelPrintException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Coordinates offline PNG download/sharing and PDF label printing.
class LabelPrintService {
  LabelPrintService({
    LabelPdfGenerator? pdfGenerator,
    LabelPngExporter? pngExporter,
    LabelFontLoader? loadFont,
    LabelLayoutPrinter? layoutPdf,
    LabelPdfSharer? sharePdf,
    LabelFileSaverFn? saveFile,
  }) : _pdfGenerator = pdfGenerator ?? const LabelPdfGenerator(),
       _pngExporter = pngExporter ?? const LabelPngExporter(),
       _loadFont = loadFont ?? _defaultLoadFont,
       _layoutPdf = layoutPdf ?? _defaultLayoutPdf,
       _sharePdf = sharePdf ?? _defaultSharePdf,
       _saveFile = saveFile ?? saveOrShareLabelFile;

  final LabelPdfGenerator _pdfGenerator;
  final LabelPngExporter _pngExporter;
  final LabelFontLoader _loadFont;
  final LabelLayoutPrinter _layoutPdf;
  final LabelPdfSharer _sharePdf;
  final LabelFileSaverFn _saveFile;

  static Future<pw.Font> _defaultLoadFont() async =>
      pw.Font.ttf(await rootBundle.load('assets/fonts/Roboto-Regular.ttf'));

  static Future<bool> _defaultLayoutPdf({
    required LayoutCallback onLayout,
    required String name,
    required PdfPageFormat format,
  }) => Printing.layoutPdf(onLayout: onLayout, name: name, format: format);

  static Future<bool> _defaultSharePdf({
    required Uint8List bytes,
    required String filename,
  }) => Printing.sharePdf(bytes: bytes, filename: filename);

  Future<String> exportPng(
    LabelItem item, {
    required bool isQr,
    LabelBarcodeSymbology? forcedSymbology,
  }) async {
    try {
      final bytes = isQr
          ? await _pngExporter.renderQrPng(item.code)
          : await _pngExporter.renderBarcodePng(
              item.code,
              forcedSymbology: forcedSymbology,
            );
      final filename = LabelPngExporter.buildFilename(item: item, isQr: isQr);
      await _saveFile(bytes: bytes, filename: filename, mimeType: 'image/png');
      return filename;
    } on FormatException catch (e) {
      throw LabelPrintException(e.message);
    } on Object {
      throw const LabelPrintException(
        'Không thể xuất ảnh PNG. Vui lòng thử lại.',
      );
    }
  }

  Future<bool> printSingleLabel(
    LabelItem item, {
    LabelCodeMode mode = LabelCodeMode.both,
    LabelPaperFormat paper = LabelPaperFormat.standardSingle,
  }) => printBatchLabels(
    [BatchLabelEntry(item: item)],
    mode: mode,
    paper: paper == LabelPaperFormat.a4Grid
        ? LabelPaperFormat.standardSingle
        : paper,
    filenamePrefix: 'nhan_${item.fileSlug}',
  );

  Future<bool> shareSingleLabelPdf(
    LabelItem item, {
    LabelCodeMode mode = LabelCodeMode.both,
    LabelPaperFormat paper = LabelPaperFormat.standardSingle,
  }) => shareBatchLabelsPdf(
    [BatchLabelEntry(item: item)],
    mode: mode,
    paper: paper == LabelPaperFormat.a4Grid
        ? LabelPaperFormat.standardSingle
        : paper,
    filenamePrefix: 'nhan_${item.fileSlug}',
  );

  Future<bool> printBatchLabels(
    List<BatchLabelEntry> entries, {
    LabelCodeMode mode = LabelCodeMode.both,
    LabelPaperFormat paper = LabelPaperFormat.a4Grid,
    String filenamePrefix = 'nhan_kho_hang_loat',
  }) async {
    try {
      final font = await _loadFont();
      final bytes = await _pdfGenerator.generateBatchLabelsPdf(
        entries,
        font: font,
        mode: mode,
        paper: paper,
      );
      final format = switch (paper) {
        LabelPaperFormat.a4Grid => PdfPageFormat.a4,
        LabelPaperFormat.thermal100x150 =>
          LabelPdfGenerator.thermal100x150Format,
        LabelPaperFormat.standardSingle =>
          LabelPdfGenerator.standardSingleFormat,
      };
      return await _layoutPdf(
        onLayout: (_) async => bytes,
        name: '$filenamePrefix.pdf',
        format: format,
      ).timeout(const Duration(seconds: 30));
    } on FormatException catch (e) {
      throw LabelPrintException(e.message);
    } on MissingPluginException {
      throw const LabelPrintException(
        'Thiết bị không hỗ trợ hộp thoại in trực tiếp. Hãy dùng Chia sẻ / Tải PDF.',
      );
    } on Object {
      throw const LabelPrintException(
        'Không thể mở hộp thoại in. Hãy thử xuất PDF.',
      );
    }
  }

  Future<bool> shareBatchLabelsPdf(
    List<BatchLabelEntry> entries, {
    LabelCodeMode mode = LabelCodeMode.both,
    LabelPaperFormat paper = LabelPaperFormat.a4Grid,
    String filenamePrefix = 'nhan_kho_hang_loat',
  }) async {
    try {
      final font = await _loadFont();
      final bytes = await _pdfGenerator.generateBatchLabelsPdf(
        entries,
        font: font,
        mode: mode,
        paper: paper,
      );
      return await _sharePdf(
        bytes: bytes,
        filename: '$filenamePrefix.pdf',
      ).timeout(const Duration(seconds: 30));
    } on FormatException catch (e) {
      throw LabelPrintException(e.message);
    } on MissingPluginException {
      throw const LabelPrintException('Thiết bị không hỗ trợ chia sẻ PDF.');
    } on Object {
      throw const LabelPrintException(
        'Không thể xuất hoặc chia sẻ file PDF. Vui lòng thử lại.',
      );
    }
  }
}
