import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:smart_wms/core/utils/barcode_parser.dart';
import 'package:smart_wms/features/inventory/domain/entities/location.dart';
import 'package:smart_wms/features/inventory/domain/entities/product.dart';
import 'package:smart_wms/features/labels/domain/entities/label_item.dart';
import 'package:smart_wms/features/labels/presentation/services/label_png_exporter.dart';
import 'package:smart_wms/features/labels/presentation/services/label_print_service.dart';
import 'package:smart_wms/features/labels/presentation/widgets/batch_label_print_dialog.dart';
import 'package:smart_wms/features/labels/presentation/widgets/label_preview_dialog.dart';

class _FakePngExporter extends LabelPngExporter {
  const _FakePngExporter();

  @override
  Future<Uint8List> renderQrPng(
    String data, {
    int sizePx = 600,
    int quietZonePx = 48,
    String? caption,
  }) async => Uint8List.fromList([137, 80, 78, 71, 13, 10, 26, 10]);

  @override
  Future<Uint8List> renderBarcodePng(
    String data, {
    int widthPx = 800,
    int heightPx = 320,
    int quietZonePx = 36,
    bool showCaption = true,
    LabelBarcodeSymbology? forcedSymbology,
  }) async => Uint8List.fromList([137, 80, 78, 71, 13, 10, 26, 10]);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const product = Product(
    id: 'p-1',
    sku: 'BH-001',
    barcode: '893000000001',
    name: 'Găng tay bảo hộ',
    unit: 'đôi',
    minSafetyStock: 20,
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

  group('Label dialogs', () {
    testWidgets(
      'LabelPreviewDialog renders cleanly at 390px and triggers PNG/PDF/print',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final savedFiles = <String>[];
        var layoutCalls = 0;
        var shareCalls = 0;
        final font = await loadFont();

        final service = LabelPrintService(
          pngExporter: const _FakePngExporter(),
          loadFont: () async => font,
          saveFile:
              ({required bytes, required filename, required mimeType}) async {
                savedFiles.add('$filename:$mimeType:${bytes.length}');
              },
          layoutPdf:
              ({required onLayout, required name, required format}) async {
                layoutCalls++;
                await onLayout(format);
                return false;
              },
          sharePdf: ({required bytes, required filename}) async {
            shareCalls++;
            return true;
          },
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () => LabelPreviewDialog.show(
                    context,
                    item: LabelItem.fromProduct(product),
                    printService: service,
                  ),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('893000000001'), findsWidgets);

        await tester.ensureVisible(find.text('Tải PNG QR'));
        await tester.tap(find.text('Tải PNG QR'));
        await tester.pumpAndSettle();
        expect(
          savedFiles.single,
          contains('qr_product_BH-001_893000000001.png'),
        );

        await tester.ensureVisible(find.text('Tải PDF'));
        await tester.tap(find.text('Tải PDF'));
        await tester.pumpAndSettle();
        expect(shareCalls, 1);

        await tester.ensureVisible(find.text('In nhãn'));
        await tester.tap(find.text('In nhãn'));
        await tester.pumpAndSettle();
        expect(layoutCalls, 1);
        expect(find.text('Đã hủy thao tác in nhãn.'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'BatchLabelPrintDialog adjusts copy counts and paginates summary',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        var printedBytes = 0;
        final font = await loadFont();
        final service = LabelPrintService(
          pngExporter: const _FakePngExporter(),
          loadFont: () async => font,
          layoutPdf:
              ({required onLayout, required name, required format}) async {
                final bytes = await onLayout(format);
                printedBytes = bytes.length;
                return true;
              },
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: BatchLabelPrintDialog(
                initialItems: [
                  LabelItem.fromProduct(product),
                  LabelItem.fromLocation(location),
                ],
                printService: service,
              ),
            ),
          ),
        );

        expect(find.text('Tổng 2 nhãn · 1 trang'), findsOneWidget);

        // Increase first item's copy count 7 times so total reaches 9 (2 pages on A4).
        final addButtons = find.byIcon(Icons.add_circle_outline);
        for (var i = 0; i < 7; i++) {
          await tester.tap(addButtons.first);
          await tester.pump();
        }
        expect(find.text('Tổng 9 nhãn · 2 trang'), findsOneWidget);

        await tester.tap(find.text('In hàng loạt'));
        await tester.pumpAndSettle();
        expect(printedBytes, greaterThan(100));
        expect(tester.takeException(), isNull);
      },
    );
  });
}
