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
}
