import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_wms/core/services/image_ocr_service.dart';
import 'package:smart_wms/features/inbound/presentation/widgets/ocr_scan_screen.dart';

class _FakeImageOcrService implements ImageOcrService {
  _FakeImageOcrService({this.result, this.error, this.pending});

  ImageOcrResult? result;
  final Exception? error;
  Completer<ImageOcrResult?>? pending;
  final revoked = <String>[];

  @override
  Future<ImageOcrResult?> pickAndRecognize({
    required OcrProgressCallback onProgress,
  }) async {
    onProgress('recognizing text', 0.65);
    if (error case final error?) throw error;
    if (pending case final future?) return future.future;
    return result;
  }

  @override
  void revokePreview(String previewUrl) => revoked.add(previewUrl);
}

void main() {
  testWidgets('image OCR result can be reviewed, edited and applied', (
    tester,
  ) async {
    Map<String, String>? applied;
    await tester.pumpWidget(
      MaterialApp(
        home: OcrScanScreen(
          ocrService: _FakeImageOcrService(
            result: const ImageOcrResult(
              previewUrl: 'about:blank',
              text: 'LOT: ABC-123\nEXP: 25/12/2027',
            ),
          ),
          onApply: (values) => applied = values,
        ),
      ),
    );

    await tester.tap(find.text('Chọn ảnh'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Kiểm tra và chỉnh kết quả'),
      240,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pumpAndSettle();

    final fields = tester
        .widgetList<TextField>(find.byType(TextField))
        .toList();
    expect(fields[0].controller!.text, 'LOT: ABC-123\nEXP: 25/12/2027');
    expect(fields[1].controller!.text, 'ABC-123');
    expect(fields[2].controller!.text, '25/12/2027');

    await tester.enterText(find.byType(TextField).at(1), 'MANUAL-LOT');
    await tester.tap(find.text('Dùng kết quả xem trước'));
    expect(applied, {'lotNumber': 'MANUAL-LOT', 'expiryDate': '25/12/2027'});
    expect(tester.takeException(), isNull);
  });

  testWidgets('OCR failure shows a localized recovery message', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: OcrScanScreen(
          ocrService: _FakeImageOcrService(error: Exception('browser detail')),
        ),
      ),
    );

    await tester.tap(find.text('Chọn ảnh'));
    await tester.pump();
    await tester.pump();

    expect(find.textContaining('Không nhận diện được ảnh'), findsOneWidget);
    expect(find.textContaining('browser detail'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('cancel and empty OCR keep the previous result', (tester) async {
    final service = _FakeImageOcrService(
      result: const ImageOcrResult(
        previewUrl: 'about:first',
        text: 'LOT: ABC123',
      ),
    );
    await tester.pumpWidget(
      MaterialApp(home: OcrScanScreen(ocrService: service)),
    );
    final choose = find.text('Chọn ảnh');
    await tester.tap(choose);
    await tester.pumpAndSettle();

    final pending = Completer<ImageOcrResult?>();
    service.pending = pending;
    await tester.tap(choose);
    await tester.pump();
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
    pending.complete();
    await tester.pumpAndSettle();
    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(find.text('LOT: ABC123'), findsOneWidget);
    expect(service.revoked, isEmpty);

    service
      ..pending = null
      ..result = const ImageOcrResult(previewUrl: 'about:blank', text: '  ');
    await tester.tap(choose);
    await tester.pumpAndSettle();
    expect(find.textContaining('Không tìm thấy văn bản'), findsOneWidget);
    expect(find.text('LOT: ABC123'), findsOneWidget);
    expect(service.revoked, ['about:blank']);
    await tester.pumpWidget(const SizedBox.shrink());
    expect(service.revoked, ['about:blank', 'about:first']);
  });

  testWidgets('closing during recognition discards and releases late preview', (
    tester,
  ) async {
    final pending = Completer<ImageOcrResult?>();
    final service = _FakeImageOcrService(pending: pending);
    await tester.pumpWidget(
      MaterialApp(home: OcrScanScreen(ocrService: service)),
    );
    await tester.tap(find.text('Chọn ảnh'));
    await tester.pump();
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    pending.complete(
      const ImageOcrResult(previewUrl: 'about:late', text: 'lot'),
    );
    await tester.pump();
    expect(service.revoked, ['about:late']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('manual edits update apply and invalid expiry blocks handoff', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    Map<String, String>? applied;
    await tester.pumpWidget(
      MaterialApp(
        home: OcrScanScreen(
          ocrService: _FakeImageOcrService(),
          onApply: (values) => applied = values,
        ),
      ),
    );
    final raw = find.byType(TextField).first;
    await tester.enterText(raw, 'SKU: UNKNOWN\nSL: 10\nNSX: 02/03/2028');
    await tester.tap(find.text('Phân tích văn bản đã nhập'));
    await tester.pumpAndSettle();
    final apply = find.widgetWithText(FilledButton, 'Dùng kết quả xem trước');
    expect(tester.widget<FilledButton>(apply).onPressed, isNull);
    final expiry = find.widgetWithText(TextField, 'Hạn sử dụng (dd/MM/yyyy)');
    await tester.enterText(expiry, '31/02/2028');
    await tester.pumpAndSettle();
    expect(find.textContaining('Nhập ngày hợp lệ'), findsOneWidget);
    expect(tester.widget<FilledButton>(apply).onPressed, isNull);
    await tester.enterText(expiry, '29/02/2028');
    await tester.pumpAndSettle();
    await tester.ensureVisible(apply);
    await tester.tap(apply);
    expect(applied, {'expiryDate': '29/02/2028'});
  });

  testWidgets('a new recognition needs consent to replace reviewer edits', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final service = _FakeImageOcrService(
      result: const ImageOcrResult(previewUrl: 'about:old', text: 'LOT: OLD'),
    );
    await tester.pumpWidget(
      MaterialApp(home: OcrScanScreen(ocrService: service)),
    );
    final choose = find.text('Chọn ảnh');
    await tester.tap(choose);
    await tester.pumpAndSettle();
    final lot = find.widgetWithText(TextField, 'Số lô');
    await tester.ensureVisible(lot);
    await tester.enterText(lot, 'CORRECTED');
    await tester.pumpAndSettle();
    service.result = const ImageOcrResult(
      previewUrl: 'about:new',
      text: 'LOT: NEW',
    );
    await tester.ensureVisible(choose);
    await tester.tap(choose);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Giữ kết quả cũ'));
    await tester.pumpAndSettle();
    expect(find.text('CORRECTED'), findsOneWidget);
    expect(service.revoked, ['about:new']);

    await tester.tap(choose);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dùng ảnh mới'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(lot).controller!.text, 'NEW');
    expect(service.revoked, ['about:new', 'about:old']);
  });
}
