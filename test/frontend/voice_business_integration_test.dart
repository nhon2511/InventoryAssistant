import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:smart_wms/core/di/ai_assistant_providers.dart';
import 'package:smart_wms/core/di/auth_providers.dart';
import 'package:smart_wms/core/di/inventory_providers.dart';
import 'package:smart_wms/core/enums/order_type.dart';
import 'package:smart_wms/core/network/nest_api_client.dart';
import 'package:smart_wms/core/preview/preview_repository.dart';
import 'package:smart_wms/core/services/speech_service.dart';
import 'package:smart_wms/features/ai_assistant/data/datasources/nest_ai_remote_datasource.dart';
import 'package:smart_wms/features/ai_assistant/domain/entities/order_draft_preview.dart';
import 'package:smart_wms/features/ai_assistant/presentation/widgets/ai_chat_screen.dart';
import 'package:smart_wms/features/orders/presentation/controllers/order_workspace_controller.dart';
import 'package:smart_wms/features/orders/presentation/widgets/order_form_screen.dart';
import 'package:speech_to_text/speech_recognition_result.dart';

const _parse = '/api/v1/ai/parse-intent';
const _stock = '/api/v1/ai/query-stock';
final _input = find.byType(TextField);
final _send = find.byIcon(Icons.send);
final _restore = find.widgetWithText(TextButton, 'Điền lại câu hỏi vừa lỗi');

class _Dictation extends SpeechService {
  late ValueChanged<SpeechRecognitionResult> _onResult;
  late VoidCallback done;

  @override
  Future<void> startListening({
    required ValueChanged<SpeechRecognitionResult> onResult,
    required VoidCallback onDone,
    required ValueChanged<SpeechFailure> onFailure,
    String localeId = 'vi-VN',
    Duration listenFor = const Duration(seconds: 30),
    Duration pauseFor = const Duration(seconds: 3),
  }) async {
    _onResult = onResult;
    done = onDone;
  }

  void result(String text) => _onResult(
    SpeechRecognitionResult([
      SpeechRecognitionWords(text, null, 1),
    ], ResultType.partial.value),
  );

  @override
  Future<void> cancelListening() async {}
}

http.Response _ok(Map<String, Object?> data) => http.Response(
  jsonEncode({'success': true, 'data': data}),
  200,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

http.Response _intent(
  String intent,
  Map<String, String> entities, {
  double confidence = .95,
}) => _ok({'intent': intent, 'confidence': confidence, 'entities': entities});

class _Scenario {
  _Scenario(this.tester);
  final WidgetTester tester;
  final speech = _Dictation();
  final catalog = PreviewRepository();
  final calls = <({String path, Map<String, dynamic> body})>[];
  OrderDraftPreview? openedPreview;

  String get text => tester.widget<TextField>(_input).controller!.text;

  Future<void> mount(
    FutureOr<http.Response> Function(http.Request) reply,
  ) async {
    tester.view.physicalSize = const Size(1000, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(catalog.dispose);
    await catalog.signIn(email: 'staff@preview.local', password: 'test');
    final client = MockClient((request) async {
      expect(request.method, 'POST');
      calls.add((
        path: request.url.path,
        body: jsonDecode(request.body) as Map<String, dynamic>,
      ));
      return reply(request);
    });
    addTearDown(client.close);
    final router = GoRouter(
      initialLocation: '/ai-chat',
      routes: [
        GoRoute(path: '/ai-chat', builder: (_, _) => const AiChatScreen()),
        GoRoute(
          path: '/ai-draft',
          builder: (_, state) {
            final preview = state.extra! as OrderDraftPreview;
            openedPreview = preview;
            return OrderFormScreen(
              type: preview.type,
              initialItems: preview.items,
              initialNote: preview.note,
            );
          },
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          speechServiceProvider.overrideWithValue(speech),
          aiRemoteDataSourceProvider.overrideWithValue(
            NestAiRemoteDataSource(
              NestApiClient(
                client,
                () => 'fixture',
                baseUrl: 'https://api.example.test',
              ),
            ),
          ),
          authRepositoryProvider.overrideWithValue(catalog),
          inventoryRepositoryProvider.overrideWithValue(catalog),
          orderWorkflowRepositoryProvider.overrideWithValue(catalog),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> dictate(String words, {bool finish = true}) async {
    await tester.tap(find.byTooltip('Nhập bằng giọng nói'));
    await tester.pump();
    speech.result(words);
    if (finish) speech.done();
    await tester.pumpAndSettle();
  }
}

void main() {
  testWidgets('voice stock query sends only the reviewed text once', (
    tester,
  ) async {
    final probe = _Scenario(tester);
    final pending = Completer<http.Response>();
    await probe.mount(
      (request) => switch (request.url.path) {
        _parse => pending.future,
        _stock => _ok({'answer': 'Còn 15 đôi trong kho thử nghiệm.'}),
        _ => throw StateError('unexpected write or endpoint'),
      },
    );

    await probe.dictate('   ');
    await tester.tap(_send);
    await tester.pumpAndSettle();
    expect(probe.calls, isEmpty);

    await probe.dictate('Nội dung tạm', finish: false);
    await tester.tap(find.text('Hủy nghe'));
    probe.speech.result('Kết quả đến muộn');
    await tester.pumpAndSettle();
    expect(probe.text, isEmpty);
    expect(probe.calls, isEmpty);

    final previousSubmit = tester.widget<TextField>(_input).onSubmitted!;
    await probe.dictate('Còn bao nhiêu găng tay mã BH-002?', finish: false);
    previousSubmit(probe.text);
    await tester.tap(_send, warnIfMissed: false);
    expect(probe.calls, isEmpty);
    probe.speech.done();
    await tester.pumpAndSettle();
    expect(probe.text, 'Còn bao nhiêu găng tay mã BH-002?');
    const reviewed = 'Còn bao nhiêu găng tay mã BH-001?';
    await tester.enterText(_input, reviewed);
    await tester.tap(_send);
    await tester.tap(_send, warnIfMissed: false);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(probe.calls.single.path, _parse);
    expect(probe.calls.single.body, {'text': reviewed});
    pending.complete(_intent('query_stock', {'sku': 'BH-001'}));
    await tester.pumpAndSettle();
    expect(probe.calls.map((c) => c.path), [_parse, _stock]);
    expect(probe.calls.last.body, {'sku': 'BH-001'});
    expect(find.text('Còn 15 đôi trong kho thử nghiệm.'), findsOneWidget);
    expect(probe.catalog.orders.length, 3);
  });

  for (final type in OrderType.values) {
    final inbound = type == OrderType.inbound;
    testWidgets(
      'voice ${type.name} preview needs confirmation and writes nothing',
      (tester) async {
        final probe = _Scenario(tester);
        final reviewed =
            '${inbound ? 'Nhập' : 'Xuất'} 4 đôi BH-001 ở LOC-A010101';
        await probe.mount((request) {
          expect(request.url.path, _parse);
          return _intent('create_order', {
            'type': type.dbValue,
            'sku': 'BH-001',
            'location': 'LOC-A010101',
            'quantity': '4',
            'lot_number': 'LOT-06E2',
            'expiry_date': '2028-02-29',
          });
        });
        await probe.dictate(reviewed);
        expect(probe.calls, isEmpty);
        expect(probe.catalog.orders.length, 3);

        await tester.tap(_send);
        await tester.pumpAndSettle();
        expect(probe.calls.single.body, {'text': reviewed});
        expect(find.text('Mở form để kiểm tra'), findsOneWidget);
        expect(probe.openedPreview, isNull);
        expect(probe.catalog.orders.length, 3);

        await tester.tap(find.text('Hủy'));
        await tester.pumpAndSettle();
        expect(probe.openedPreview, isNull);
        expect(probe.calls, hasLength(1));

        await probe.dictate(reviewed);
        await tester.tap(_send);
        await tester.pumpAndSettle();
        final open = tester.widget<FilledButton>(
          find.widgetWithText(FilledButton, 'Mở form để kiểm tra'),
        );
        open.onPressed!();
        open.onPressed!();
        await tester.pumpAndSettle();

        final preview = probe.openedPreview!;
        final line = preview.items.single;
        expect(preview.type, type);
        expect(line.productId, 'p-1');
        expect(line.locationId, 'l-1');
        expect(line.expectedQuantity, 4);
        expect(line.lotNumber, 'LOT-06E2');
        expect(line.expiryDate, DateTime(2028, 2, 29));
        expect(find.byType(OrderFormScreen), findsOneWidget);
        expect(probe.calls.map((c) => c.path), [_parse, _parse]);
        expect(probe.catalog.orders.length, 3);
      },
    );
  }

  for (final kind in [
    'unclear',
    'unsupported',
    'provider unavailable',
    'connection lost',
  ]) {
    testWidgets('voice input can be recovered after $kind', (tester) async {
      final probe = _Scenario(tester);
      const reviewed = 'Kiểm tra tồn găng tay';
      await probe.mount(
        (request) => switch (kind) {
          'unclear' => _intent('unknown', {}, confidence: .1),
          'unsupported' => _intent('report', {}),
          'provider unavailable' => http.Response('{}', 503),
          _ when request.url.path == _parse => _intent('query_stock', {
            'sku': 'BH-001',
          }),
          _ => throw http.ClientException('fixture connection lost'),
        },
      );
      await probe.dictate(reviewed);
      await tester.tap(_send);
      await tester.pumpAndSettle();
      expect(probe.calls.first.body, {'text': reviewed});
      final sent = kind == 'connection lost' ? [_parse, _stock] : [_parse];
      expect(probe.calls.map((c) => c.path), sent);
      expect(find.text('Mở form để kiểm tra'), findsNothing);

      final previousRestore = tester.widget<TextButton>(_restore).onPressed!;
      await probe.dictate('Bản ghi khác', finish: false);
      previousRestore();
      expect(probe.text, 'Bản ghi khác');
      expect(tester.widget<TextButton>(_restore).onPressed, isNull);
      await tester.tap(find.text('Hủy nghe'));
      await tester.pumpAndSettle();

      await tester.enterText(_input, 'Nội dung mới chưa gửi');
      await tester.tap(_restore);
      await tester.pumpAndSettle();
      expect(probe.text, 'Nội dung mới chưa gửi');
      await tester.enterText(_input, '');
      await tester.tap(_restore);
      await tester.pumpAndSettle();
      expect(probe.text, reviewed);
      expect(probe.calls.map((c) => c.path), sent);
      expect(probe.catalog.orders.length, 3);
    });
  }

  testWidgets('voice draft with no quantity cannot open the order form', (
    tester,
  ) async {
    final probe = _Scenario(tester);
    await probe.mount(
      (request) => _intent('create_order', {
        'type': 'INBOUND',
        'sku': 'BH-001',
        'location': 'LOC-A010101',
      }),
    );
    await probe.dictate('Nhập găng tay vào vị trí LOC-A010101');
    await tester.tap(_send);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mở form để kiểm tra'));
    await tester.pumpAndSettle();
    expect(find.textContaining('thiếu số lượng nguyên'), findsOneWidget);
    expect(probe.openedPreview, isNull);
    expect(probe.calls.single.path, _parse);
    expect(probe.catalog.orders.length, 3);
  });
}
