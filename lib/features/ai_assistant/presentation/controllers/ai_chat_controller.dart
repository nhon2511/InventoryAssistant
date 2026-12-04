import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:smart_wms/core/di/ai_assistant_providers.dart';
import 'package:smart_wms/core/errors/failures.dart';
import 'package:smart_wms/features/ai_assistant/domain/entities/chat_message.dart';
import 'package:smart_wms/features/ai_assistant/domain/entities/order_draft.dart';
import 'package:smart_wms/features/ai_assistant/domain/usecases/create_draft_order_usecase.dart';
import 'package:smart_wms/features/ai_assistant/domain/usecases/parse_intent_usecase.dart';
import 'package:smart_wms/features/ai_assistant/domain/usecases/query_stock_usecase.dart';

part 'ai_chat_controller.g.dart';

/// Controller managing the AI assistant chat conversation.
@riverpod
class AiChatController extends _$AiChatController {
  late final ParseIntentUseCase _parseIntent;
  late final QueryStockUseCase _queryStock;
  late final CreateDraftOrderUseCase _createDraftOrder;

  @override
  AiChatState build() {
    _parseIntent = ref.watch(parseIntentUseCaseProvider);
    _queryStock = ref.watch(queryStockUseCaseProvider);
    _createDraftOrder = ref.watch(createDraftOrderUseCaseProvider);

    return const AiChatState();
  }

  /// Processes a user message: parse intent → execute action → respond.
  Future<void> sendMessage(String userText) async {
    if (userText.trim().isEmpty || state.isProcessing) return;

    // Add user message to chat history.
    final userMessage = ChatMessage(
      role: ChatRole.user,
      content: userText,
      timestamp: DateTime.now(),
    );
    state = state.copyWith(
      messages: [...state.messages, userMessage],
      isProcessing: true,
      error: null,
      lastFailedText: null,
    );

    // Step 1: Parse intent via LLM Edge Function.
    final intentResult = await _parseIntent(userText);

    await intentResult.fold(
      (failure) async {
        final message = _localizedFailure(failure);
        final errorMessage = ChatMessage(
          role: ChatRole.assistant,
          content: message,
          timestamp: DateTime.now(),
        );
        state = state.copyWith(
          messages: [...state.messages, errorMessage],
          isProcessing: false,
          error: message,
          lastFailedText: userText,
        );
      },
      (intent) async {
        if (!intent.isConfident) {
          final msg = ChatMessage(
            role: ChatRole.assistant,
            content:
                'Xin lỗi, tôi không hiểu rõ yêu cầu. '
                'Bạn có thể nói rõ hơn được không?',
            timestamp: DateTime.now(),
          );
          state = state.copyWith(
            messages: [...state.messages, msg],
            isProcessing: false,
            lastFailedText: userText,
          );
          return;
        }

        // Step 2: Execute action based on intent.
        switch (intent.intent) {
          case 'query_stock':
            await _handleQueryStock(intent.entities, userText);
          case 'create_order':
          case 'create_inbound_draft':
          case 'create_outbound_draft':
            await _handleCreateOrder(intent.entities, userText);
          default:
            final msg = ChatMessage(
              role: ChatRole.assistant,
              content:
                  'Tôi nhận được yêu cầu "${intent.intent}" '
                  'nhưng chưa hỗ trợ xử lý.',
              timestamp: DateTime.now(),
            );
            state = state.copyWith(
              messages: [...state.messages, msg],
              isProcessing: false,
              lastFailedText: userText,
            );
        }
      },
    );
  }

  Future<void> _handleQueryStock(
    Map<String, String> entities,
    String userText,
  ) async {
    final result = await _queryStock(entities);
    final content = result.fold(
      (failure) => 'Lỗi khi truy vấn: ${_localizedFailure(failure)}',
      (answer) => answer,
    );

    final msg = ChatMessage(
      role: ChatRole.assistant,
      content: content,
      timestamp: DateTime.now(),
    );
    state = state.copyWith(
      messages: [...state.messages, msg],
      isProcessing: false,
      lastFailedText: result.isLeft() ? userText : null,
    );
  }

  Future<void> _handleCreateOrder(
    Map<String, String> entities,
    String userText,
  ) async {
    final result = await _createDraftOrder(entities);
    result.fold(
      (failure) {
        final message = _localizedFailure(failure);
        final msg = ChatMessage(
          role: ChatRole.assistant,
          content: 'Không thể tạo phiếu nháp: $message',
          timestamp: DateTime.now(),
        );
        state = state.copyWith(
          messages: [...state.messages, msg],
          isProcessing: false,
          error: message,
          lastFailedText: userText,
        );
      },
      (draft) {
        final msg = ChatMessage(
          role: ChatRole.assistant,
          content:
              'AI đã tạo bản nháp **${draft.orderTypeLabel}** '
              'với ${draft.items.length} mặt hàng. '
              'Vui lòng kiểm tra và xác nhận bên dưới.',
          timestamp: DateTime.now(),
        );
        state = state.copyWith(
          messages: [...state.messages, msg],
          isProcessing: false,
          pendingDraft: draft,
        );
      },
    );
  }

  /// Clears the pending draft after confirmation or cancellation.
  void clearDraft() {
    state = state.copyWith(pendingDraft: null);
  }

  /// Clears the chat history.
  void clearChat() {
    state = const AiChatState();
  }

  String _localizedFailure(Failure failure) {
    if (failure is AiFailure) {
      if (failure.statusCode == 503) return failure.message;
      return 'Không thể xử lý yêu cầu AI. Vui lòng thử lại.';
    }
    return failure.message;
  }
}

/// State for the AI chat conversation.
class AiChatState {
  const AiChatState({
    this.messages = const [],
    this.isProcessing = false,
    this.pendingDraft,
    this.error,
    this.lastFailedText,
  });

  final List<ChatMessage> messages;
  final bool isProcessing;
  final OrderDraft? pendingDraft;
  final String? error;
  final String? lastFailedText;

  /// Backwards-compatible alias for callers that refer to the pending draft
  /// as the current draft.
  OrderDraft? get draft => pendingDraft;

  AiChatState copyWith({
    List<ChatMessage>? messages,
    bool? isProcessing,
    Object? pendingDraft = _unset,
    Object? error = _unset,
    Object? lastFailedText = _unset,
  }) {
    return AiChatState(
      messages: messages ?? this.messages,
      isProcessing: isProcessing ?? this.isProcessing,
      pendingDraft: identical(pendingDraft, _unset)
          ? this.pendingDraft
          : pendingDraft as OrderDraft?,
      error: identical(error, _unset) ? this.error : error as String?,
      lastFailedText: identical(lastFailedText, _unset)
          ? this.lastFailedText
          : lastFailedText as String?,
    );
  }

  static const _unset = Object();
}
