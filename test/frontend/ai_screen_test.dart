import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:go_router/go_router.dart';
import 'package:smart_wms/core/di/ai_assistant_providers.dart';
import 'package:smart_wms/core/di/inventory_providers.dart';
import 'package:smart_wms/core/enums/order_type.dart';
import 'package:smart_wms/core/errors/failures.dart';
import 'package:smart_wms/core/preview/preview_ai_repository.dart';
import 'package:smart_wms/core/preview/preview_repository.dart';
import 'package:smart_wms/core/services/speech_service.dart';
import 'package:smart_wms/core/utils/typedefs.dart';
import 'package:smart_wms/features/ai_assistant/data/datasources/ai_remote_datasource.dart';
import 'package:smart_wms/features/ai_assistant/domain/entities/order_draft_preview.dart';
import 'package:smart_wms/features/ai_assistant/domain/entities/parsed_intent.dart';
import 'package:smart_wms/features/ai_assistant/domain/repositories/ai_assistant_repository.dart';
import 'package:smart_wms/features/ai_assistant/presentation/widgets/ai_chat_screen.dart';
import 'package:smart_wms/features/inbound/domain/entities/warehouse_order.dart';
import 'package:smart_wms/features/inventory/domain/entities/inventory_item.dart';
import 'package:smart_wms/features/orders/presentation/widgets/order_form_screen.dart';
import 'package:speech_to_text/speech_recognition_result.dart';

import 'frontend_widgets_test.dart' show harness;

class _LostDraftResponse extends PreviewRepository {
  final firstResponse = Completer<void>();
  final sent = <(String, String?, List<WarehouseOrderItem>)>[];

  @override
  FutureEither<WarehouseOrder> saveDraft({
    required OrderType type,
    required String createdBy,
    required List<WarehouseOrderItem> items,
    required String requestId,
    String? note,
  }) async {
    sent.add((requestId, note, items));
    final saved = await super.saveDraft(
      type: type,
      createdBy: createdBy,
      items: items,
      requestId: requestId,
      note: note,
    );
    if (sent.length == 1) {
      await firstResponse.future;
      return const Left(ServerFailure(message: 'Mất kết nối sau khi gửi.'));
    }
    return saved;
  }
}

class _FakeSpeechService extends SpeechService {
  @override
  Future<void> startListening({
    required ValueChanged<SpeechRecognitionResult> onResult,
    required VoidCallback onDone,
    required ValueChanged<SpeechFailure> onFailure,
    String localeId = 'vi-VN',
    Duration listenFor = const Duration(seconds: 30),
    Duration pauseFor = const Duration(seconds: 3),
  }) async {
    onResult(
      SpeechRecognitionResult([
        const SpeechRecognitionWords('hỏi tồn kho', null, 1),
      ], ResultType.finalResult.value),
    );
    onDone();
  }

  @override
  Future<void> cancelListening() async {}

  @override
  void dispose() {}
}

class _PendingAi implements AiAssistantRepository {
  final parsed = Completer<Either<Failure, ParsedIntent>>();
  int calls = 0;
  @override
  Future<Either<Failure, ParsedIntent>> parseIntent(String text) {
    calls++;
    return parsed.future;
  }

  @override
  Future<Either<Failure, String>> queryStock(
    Map<String, String> entities,
  ) async => const Right('MOCK answer');
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets(
    'lost draft response keeps fields and replays the same save once',
    (tester) async {
      final repository = _LostDraftResponse();
      addTearDown(repository.dispose);
      await repository.signIn(email: 'staff@preview.local', password: 'test');
      final router = GoRouter(
        initialLocation: '/ai-draft',
        routes: [
          GoRoute(
            path: '/ai-draft',
            builder: (_, _) => OrderFormScreen(
              type: OrderType.inbound,
              initialNote: 'Nháp synthetic',
              initialItems: [
                WarehouseOrderItem(
                  id: 'preview',
                  orderId: '',
                  productId: 'p-1',
                  locationId: 'l-1',
                  expectedQuantity: 2,
                  actualQuantity: 0,
                  lotNumber: 'LOT-AI',
                  expiryDate: DateTime(2099, 6, 15),
                ),
              ],
            ),
          ),
          GoRoute(
            path: '/inbound/:id',
            builder: (_, _) => const Scaffold(body: Text('Đã mở phiếu')),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        harness(
          repository,
          MaterialApp.router(routerConfig: router),
          router: true,
        ),
      );
      await tester.pumpAndSettle();
      final save = find.text('Xác nhận lưu nháp');
      await tester.tap(save);
      await tester.tap(save);
      await tester.pump();
      expect(repository.sent, hasLength(1));
      expect(repository.orders, hasLength(4));
      repository.firstResponse.complete();
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Chưa xác nhận được kết quả lưu'),
        findsOneWidget,
      );
      final note = tester.widget<TextFormField>(
        find.byType(TextFormField).first,
      );
      expect(note.controller?.text, 'Nháp synthetic');
      expect(note.enabled, isFalse);
      expect(repository.sent.single.$3.single.lotNumber, 'LOT-AI');
      expect(
        repository.sent.single.$3.single.expiryDate,
        DateTime(2099, 6, 15),
      );
      await tester.tap(find.text('Thử lưu lại cùng yêu cầu'));
      await tester.pumpAndSettle();
      expect(repository.sent, hasLength(2));
      expect(repository.sent.last, repository.sent.first);
      expect(repository.orders, hasLength(4));
      expect(find.text('Đã mở phiếu'), findsOneWidget);
    },
  );

  testWidgets('keyboard send while AI is processing retains unsent input', (
    tester,
  ) async {
    final ai = _PendingAi();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [aiAssistantRepositoryProvider.overrideWithValue(ai)],
        child: const MaterialApp(home: AiChatScreen()),
      ),
    );
    await tester.enterText(find.byType(TextField), 'First query');
    await tester.tap(find.byTooltip('Gửi tin nhắn'));
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'Second query');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      'Second query',
    );
    expect(ai.calls, 1);
    ai.parsed.complete(
      const Right(ParsedIntent(intent: 'query_stock', confidence: 1)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Gửi tin nhắn'));
    await tester.pumpAndSettle();
    expect(ai.calls, 2);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      isEmpty,
    );
  });
  testWidgets('voice fills text and waits for explicit send', (tester) async {
    final speech = _FakeSpeechService();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          speechServiceProvider.overrideWithValue(speech),
          aiRemoteDataSourceProvider.overrideWithValue(
            const UnavailableAiRemoteDataSource(),
          ),
        ],
        child: const MaterialApp(home: AiChatScreen()),
      ),
    );
    await tester.tap(find.byIcon(Icons.mic_none));
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      'hỏi tồn kho',
    );
    expect(find.text('hỏi tồn kho'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(find.textContaining('tạm chưa khả dụng'), findsNothing);
    expect(find.textContaining('AI chỉ đề xuất'), findsOneWidget);
  });

  testWidgets('unverified AI gives honest error without Supabase call', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          aiRemoteDataSourceProvider.overrideWithValue(
            const UnavailableAiRemoteDataSource(),
          ),
        ],
        child: const MaterialApp(home: AiChatScreen()),
      ),
    );
    await tester.enterText(find.byType(TextField), 'Tồn kho còn bao nhiêu?');
    await tester.tap(find.byIcon(Icons.send));
    await tester.pumpAndSettle();
    expect(find.textContaining('Trợ lý AI hiện chưa khả dụng'), findsOneWidget);
    expect(find.textContaining('Đã lưu phiếu thành công'), findsNothing);
    await tester.tap(find.text('Điền lại câu hỏi vừa lỗi'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      isNotEmpty,
    );
  });

  testWidgets('AI draft suggestion opens form only after user action', (
    tester,
  ) async {
    final repository = PreviewRepository();
    addTearDown(repository.dispose);
    final router = GoRouter(
      initialLocation: '/ai-chat',
      routes: [
        GoRoute(path: '/ai-chat', builder: (_, _) => const AiChatScreen()),
        GoRoute(
          path: '/ai-draft',
          builder: (_, state) {
            final preview = state.extra! as OrderDraftPreview;
            expect(preview.items.single.productId, 'p-1');
            expect(preview.items.single.locationId, 'l-1');
            expect(preview.items.single.expectedQuantity, 5);
            return const Scaffold(body: Text('Form phiếu nhập'));
          },
        ),
        GoRoute(
          path: '/outbound/new',
          builder: (_, _) => const Scaffold(body: Text('Form phiếu xuất')),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          aiAssistantRepositoryProvider.overrideWithValue(
            PreviewAiRepository(repository),
          ),
          inventoryRepositoryProvider.overrideWithValue(repository),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.enterText(find.byType(TextField), 'phiếu nhập nháp');
    await tester.tap(find.byIcon(Icons.send));
    await tester.pumpAndSettle();
    expect(find.text('Mở form để kiểm tra'), findsOneWidget);
    expect(repository.orders.length, 3);
    Navigator.of(tester.element(find.text('Mở form để kiểm tra'))).pop();
    await tester.pumpAndSettle();
    expect(find.text('Mở form để kiểm tra'), findsNothing);
    await tester.tap(find.text('Mở lại gợi ý phiếu'));
    await tester.pumpAndSettle();
    expect(find.text('Mở form để kiểm tra'), findsOneWidget);
    final open = tester.widget<FilledButton>(
      find.ancestor(
        of: find.text('Mở form để kiểm tra'),
        matching: find.byWidgetPredicate((widget) => widget is FilledButton),
      ),
    );
    open.onPressed!();
    open.onPressed!();
    await tester.pumpAndSettle();
    expect(find.text('Form phiếu nhập'), findsOneWidget);
    expect(repository.orders.length, 3);
  });
  testWidgets(
    'outbound preview selects only stock with the suggested LOT and HSD',
    (tester) async {
      final repository = PreviewRepository();
      addTearDown(repository.dispose);
      final expiry = DateTime(2099, 6, 15);
      repository.stock.add(
        InventoryItem(
          id: 'suggested-stock',
          productId: 'p-1',
          productName: 'Găng tay bảo hộ',
          locationId: 'l-1',
          locationLabel: 'A-01-01-01',
          quantityOnHand: 10,
          quantityReserved: 0,
          lotNumber: 'LOT-AI',
          expiryDate: expiry,
        ),
      );
      await tester.pumpWidget(
        harness(
          repository,
          OrderFormScreen(
            type: OrderType.outbound,
            initialItems: [
              WarehouseOrderItem(
                id: 'preview',
                orderId: '',
                productId: 'p-1',
                locationId: 'l-1',
                expectedQuantity: 2,
                actualQuantity: 0,
                lotNumber: 'LOT-AI',
                expiryDate: expiry,
              ),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
      final lotField = find.widgetWithText(
        DropdownButtonFormField<String>,
        'Lô tồn kho *',
      );
      expect(
        tester.state<FormFieldState<String>>(lotField).value,
        'suggested-stock',
      );
      expect(repository.orders, hasLength(3));
    },
  );
}
