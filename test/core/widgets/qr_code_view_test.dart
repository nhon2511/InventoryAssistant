import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_wms/core/widgets/barcode_canvas_painter.dart';
import 'package:smart_wms/core/widgets/qr_code_view.dart';

void main() {
  group('QrCodeView', () {
    testWidgets('renders CustomPaint for valid product and location payloads', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                QrCodeView(data: '000123456789', size: 160),
                QrCodeView(data: 'LOC-A010101', size: 140),
              ],
            ),
          ),
        ),
      );

      final paints = tester
          .widgetList<CustomPaint>(find.byType(CustomPaint))
          .where((w) => w.painter is BarcodeCanvasPainter)
          .toList();
      expect(paints, hasLength(2));
      expect(
        (paints.first.painter! as BarcodeCanvasPainter).data,
        '000123456789',
      );
      expect(paints.first.size, const Size.square(160));
      expect(
        (paints.last.painter! as BarcodeCanvasPainter).data,
        'LOC-A010101',
      );
    });

    testWidgets(
      'shows localized validation message for empty or oversized code',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Column(
                children: [
                  const QrCodeView(data: '   '),
                  QrCodeView(data: 'X' * 201),
                ],
              ),
            ),
          ),
        );

        expect(find.text('Mã định danh không được để trống.'), findsOneWidget);
        expect(find.text('Mã định danh vượt quá 200 ký tự.'), findsOneWidget);
        final barcodePaints = tester
            .widgetList<CustomPaint>(find.byType(CustomPaint))
            .where((w) => w.painter is BarcodeCanvasPainter);
        expect(barcodePaints, isEmpty);
      },
    );
  });
}
