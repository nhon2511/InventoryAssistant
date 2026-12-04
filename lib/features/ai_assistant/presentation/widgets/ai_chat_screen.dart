import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:smart_wms/core/di/ai_assistant_providers.dart';
import 'package:smart_wms/features/ai_assistant/domain/entities/chat_message.dart';
import 'package:smart_wms/features/ai_assistant/domain/entities/order_draft.dart';
import 'package:smart_wms/features/ai_assistant/presentation/controllers/ai_chat_controller.dart';
import 'package:smart_wms/features/ai_assistant/presentation/widgets/voice_input_composer.dart';

class AiChatScreen extends HookConsumerWidget {
  const AiChatScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final chatState = ref.watch(aiChatControllerProvider);
    final textController = useTextEditingController();
    final scrollController = useScrollController();
    final speechService = ref.watch(speechServiceProvider);
    final previewOpen = useRef(false);

    Future<void> showPreview(OrderDraft draft) async {
      if (!context.mounted || previewOpen.value) return;
      previewOpen.value = true;
      try {
        await _showDraftPreviewSheet(context, ref, draft);
      } finally {
        previewOpen.value = false;
      }
    }

    useEffect(() {
      if (scrollController.hasClients) {
        scrollController.animateTo(
          scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
      return null;
    }, [chatState.messages.length]);

    useEffect(() {
      if (chatState.pendingDraft != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (context.mounted &&
              identical(
                ref.read(aiChatControllerProvider).pendingDraft,
                chatState.pendingDraft,
              )) {
            showPreview(chatState.pendingDraft!);
          }
        });
      }
      return null;
    }, [chatState.pendingDraft]);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Trợ lý AI Kho Hàng'),
        actions: [
          IconButton(
            tooltip: 'Xóa cuộc trò chuyện',
            icon: const Icon(Icons.delete_outline),
            onPressed: chatState.isProcessing
                ? null
                : () => ref.read(aiChatControllerProvider.notifier).clearChat(),
          ),
        ],
      ),
      body: Column(
        children: [
          const Padding(
            padding: EdgeInsets.all(8),
            child: Text(
              'AI chỉ đề xuất; hãy kiểm tra kết quả trước khi sử dụng. Giọng nói điền văn bản, bấm Gửi để xử lý.',
            ),
          ),
          Expanded(
            child: chatState.messages.isEmpty
                ? const _EmptyChat()
                : ListView.builder(
                    controller: scrollController,
                    padding: const EdgeInsets.all(16),
                    itemCount: chatState.messages.length,
                    itemBuilder: (context, index) =>
                        _ChatBubble(message: chatState.messages[index]),
                  ),
          ),
          if (chatState.isProcessing) const LinearProgressIndicator(),
          if (chatState.pendingDraft case final draft?)
            TextButton(
              onPressed: () => showPreview(draft),
              child: const Text('Mở lại gợi ý phiếu'),
            ),
          if (chatState.lastFailedText case final failedText?)
            TextButton(
              onPressed: () {
                if (textController.text.isEmpty) {
                  textController.text = failedText;
                } else {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'Hãy gửi hoặc xóa nội dung đang nhập trước.',
                      ),
                    ),
                  );
                }
              },
              child: const Text('Điền lại câu hỏi vừa lỗi'),
            ),
          VoiceInputComposer(
            speech: speechService,
            controller: textController,
            canSubmit: !chatState.isProcessing,
            onSubmit: () => _sendMessage(ref, textController),
          ),
        ],
      ),
    );
  }

  void _sendMessage(WidgetRef ref, TextEditingController controller) {
    final text = controller.text.trim();
    if (text.isNotEmpty && !ref.read(aiChatControllerProvider).isProcessing) {
      ref.read(aiChatControllerProvider.notifier).sendMessage(text);
      controller.clear();
    }
  }

  Future<void> _showDraftPreviewSheet(
    BuildContext context,
    WidgetRef ref,
    OrderDraft draft,
  ) {
    final parentContext = context;
    var openingForm = false;
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
          left: 16,
          right: 16,
          top: 24,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(draft.isInbound ? Icons.input : Icons.output),
                const SizedBox(width: 8),
                Text(
                  'Xác nhận ',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ],
            ),
            const SizedBox(height: 8),
            const Text(
              'Đây chỉ là gợi ý. Cần kiểm tra sản phẩm, vị trí và số lượng trong form trước khi lưu.',
            ),
            const SizedBox(height: 16),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 200),
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: draft.items.length,
                itemBuilder: (context, index) {
                  final item = draft.items[index];
                  return Card(
                    child: ListTile(
                      title: Text(item.productName),
                      subtitle: Text(
                        item.sku == null
                            ? 'Chưa có SKU xác thực'
                            : 'SKU gợi ý: ${item.sku}',
                      ),
                      trailing: Text('${item.quantity}'),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                OutlinedButton(
                  onPressed: () {
                    ref.read(aiChatControllerProvider.notifier).clearDraft();
                    Navigator.pop(context);
                  },
                  child: const Text('Hủy'),
                ),
                const SizedBox(width: 12),
                FilledButton.icon(
                  onPressed: () async {
                    if (openingForm) return;
                    openingForm = true;
                    try {
                      final result = await ref
                          .read(resolveOrderDraftUseCaseProvider)
                          .fromDraft(draft);
                      if (!context.mounted ||
                          !parentContext.mounted ||
                          ModalRoute.of(context)?.isCurrent != true) {
                        return;
                      }
                      result.fold(
                        (failure) {
                          ScaffoldMessenger.of(parentContext).showSnackBar(
                            SnackBar(content: Text(failure.message)),
                          );
                        },
                        (preview) {
                          ref
                              .read(aiChatControllerProvider.notifier)
                              .clearDraft();
                          Navigator.pop(context);
                          parentContext.go('/ai-draft', extra: preview);
                        },
                      );
                    } finally {
                      openingForm = false;
                    }
                  },
                  icon: const Icon(Icons.edit_note),
                  label: const Text('Mở form để kiểm tra'),
                ),
              ],
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}

class _EmptyChat extends StatelessWidget {
  const _EmptyChat();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Text(
        'Xin chào! Hãy hỏi tôi về tồn kho hoặc tạo phiếu nhé!',
        textAlign: TextAlign.center,
      ),
    );
  }
}

class _ChatBubble extends StatelessWidget {
  const _ChatBubble({required this.message});

  final ChatMessage message;

  @override
  Widget build(BuildContext context) {
    final isUser = message.role == ChatRole.user;
    final colorScheme = Theme.of(context).colorScheme;

    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.75,
        ),
        decoration: BoxDecoration(
          color: isUser
              ? colorScheme.primaryContainer
              : colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Text(message.content),
      ),
    );
  }
}
