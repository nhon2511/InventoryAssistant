import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_wms/core/utils/barcode_parser.dart';
import 'package:smart_wms/core/widgets/barcode_canvas_painter.dart';
import 'package:smart_wms/core/widgets/barcode_view.dart';

void main() {
  group('BarcodeView', () {
    testWidgets(
      'renders valid EAN-13, EAN-8, and Code 128 preserving leading zeros',
      (tester) async {
        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: Column(
                  children: [
                    BarcodeView(data: '4006381333931'),
                    BarcodeView(data: '96385074'),
                    BarcodeView(data: '000123456789'),
                    BarcodeView(data: 'LOC-A010101'),
                  ],
                ),
              ),
            ),
          ),
        );

        final paints = tester
            .widgetList<CustomPaint>(find.byType(CustomPaint))
            .where((w) => w.painter is BarcodeCanvasPainter)
            .toList();
        expect(paints, hasLength(4));
        expect(find.text('000123456789'), findsOneWidget);
        expect(find.text('LOC-A010101'), findsOneWidget);
      },
    );

    testWidgets('rejects invalid EAN-13 checksum and unsupported characters', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                BarcodeView(data: '4006381333932'),
                BarcodeView(
                  data: '893000000001',
                  forcedSymbology: LabelBarcodeSymbology.ean13,
                ),
                BarcodeView(data: 'Tiếng Việt không hỗ trợ'),
              ],
            ),
          ),
        ),
      );

      expect(
        find.text('Mã không tương thích định dạng Barcode 1D. Hãy dùng mã QR.'),
        findsNWidgets(3),
      );
      final barcodePaints = tester
          .widgetList<CustomPaint>(find.byType(CustomPaint))
          .where((w) => w.painter is BarcodeCanvasPainter);
      expect(barcodePaints, isEmpty);
    });
  });
}
