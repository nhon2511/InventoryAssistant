import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:smart_wms/features/inventory/domain/entities/location.dart';
import 'package:smart_wms/features/inventory/domain/entities/product.dart';
import 'package:smart_wms/features/labels/domain/entities/label_item.dart';
import 'package:smart_wms/features/labels/presentation/services/label_pdf_generator.dart';
import 'package:smart_wms/features/labels/presentation/services/label_print_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const generator = LabelPdfGenerator();

  const product = Product(
    id: 'p-1',
    sku: 'BH-001',
    barcode: '893000000001',
    name: 'Găng tay bảo hộ',
    unit: 'đôi',
    minSafetyStock: 20,
    description: 'Chống trượt',
  );

  const location = Location(
    id: 'l-1',
    zoneCode: 'A',
    aisleCode: '01',
    rackCode: '01',
    binCode: '01',
    locationBarcode: 'LOC-A010101',
    maxCapacityKg: 500,
  );

  Future<pw.Font> loadFont() async =>
      pw.Font.ttf(await rootBundle.load('assets/fonts/Roboto-Regular.ttf'));

  int countPdfPages(Uint8List bytes) {
    final text = latin1.decode(bytes);
    return RegExp(r'/Type\s*/Page\b').allMatches(text).length;
  }

  group('LabelPdfGenerator', () {
    test('generates single product and location PDFs', () async {
      final font = await loadFont();

      final productBytes = await generator.generateSingleLabelPdf(
        LabelItem.fromProduct(product),
        font: font,
      );
      expect(latin1.decode(productBytes.sublist(0, 5)), '%PDF-');
      expect(countPdfPages(productBytes), 1);

      final locationBytes = await generator.generateSingleLabelPdf(
        LabelItem.fromLocation(location),
        font: font,
        paper: LabelPaperFormat.thermal100x150,
      );
      expect(latin1.decode(locationBytes.sublist(0, 5)), '%PDF-');
      expect(countPdfPages(locationBytes), 1);
    });

    test(
      'paginates A4 batch labels across multiple pages by copy count',
      () async {
        final font = await loadFont();
        final entries = [
          BatchLabelEntry(item: LabelItem.fromProduct(product), copies: 6),
          BatchLabelEntry(item: LabelItem.fromLocation(location), copies: 4),
        ];

        expect(
          LabelPdfGenerator.calculatePageCount(
            entries,
            paper: LabelPaperFormat.a4Grid,
          ),
          2,
        );
        expect(
          LabelPdfGenerator.calculatePageCount(
            entries,
            paper: LabelPaperFormat.thermal100x150,
          ),
          10,
        );

        final a4Bytes = await generator.generateBatchLabelsPdf(
          entries,
          font: font,
        );
        expect(countPdfPages(a4Bytes), 2);

        final thermalBytes = await generator.generateBatchLabelsPdf(
          entries,
          font: font,
          paper: LabelPaperFormat.thermal100x150,
        );
        expect(countPdfPages(thermalBytes), 10);
      },
    );

    test(
      'LabelPrintService handles cancel and unsupported errors cleanly',
      () async {
        final font = await loadFont();
        final service = LabelPrintService(
          loadFont: () async => font,
          layoutPdf:
              ({required onLayout, required name, required format}) async {
                await onLayout(format);
                return false;
              },
          sharePdf: ({required bytes, required filename}) async => true,
          saveFile: ({
            required bytes,
            required filename,
            required mimeType,
          }) async {},
        );

        final printed = await service.printSingleLabel(
          LabelItem.fromProduct(product),
        );
        expect(printed, isFalse);

        final failingService = LabelPrintService(
          loadFont: () async => font,
          layoutPdf: ({required onLayout, required name, required format}) =>
              throw MissingPluginException('no printer'),
        );
        await expectLater(
          () => failingService.printSingleLabel(LabelItem.fromProduct(product)),
          throwsA(isA<LabelPrintException>()),
        );
      },
    );
  });
}
