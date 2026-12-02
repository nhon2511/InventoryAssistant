import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:smart_wms/core/di/inventory_providers.dart';
import 'package:smart_wms/core/services/speech_service.dart';
import 'package:smart_wms/features/ai_assistant/data/datasources/ai_remote_datasource.dart';
import 'package:smart_wms/features/ai_assistant/data/datasources/nest_ai_remote_datasource.dart';
import 'package:smart_wms/features/ai_assistant/data/repositories/ai_assistant_repository_impl.dart';
import 'package:smart_wms/features/ai_assistant/domain/repositories/ai_assistant_repository.dart';
import 'package:smart_wms/features/ai_assistant/domain/usecases/create_draft_order_usecase.dart';
import 'package:smart_wms/features/ai_assistant/domain/usecases/parse_intent_usecase.dart';
import 'package:smart_wms/features/ai_assistant/domain/usecases/query_stock_usecase.dart';
import 'package:smart_wms/features/ai_assistant/domain/usecases/resolve_order_draft_usecase.dart';

final resolveOrderDraftUseCaseProvider = Provider(
  (ref) => ResolveOrderDraftUseCase(ref.watch(inventoryRepositoryProvider)),
);

final aiRemoteDataSourceProvider = Provider<AiRemoteDataSource>((ref) {
  return NestAiRemoteDataSource(ref.watch(nestApiClientProvider));
});

final aiAssistantRepositoryProvider = Provider<AiAssistantRepository>((ref) {
  return AiAssistantRepositoryImpl(ref.watch(aiRemoteDataSourceProvider));
});

final parseIntentUseCaseProvider = Provider<ParseIntentUseCase>((ref) {
  return ParseIntentUseCase(ref.watch(aiAssistantRepositoryProvider));
});

final queryStockUseCaseProvider = Provider<QueryStockUseCase>((ref) {
  return QueryStockUseCase(ref.watch(aiAssistantRepositoryProvider));
});

final createDraftOrderUseCaseProvider = Provider<CreateDraftOrderUseCase>((
  ref,
) {
  return CreateDraftOrderUseCase(ref.watch(aiAssistantRepositoryProvider));
});

final speechServiceProvider = Provider<SpeechService>((ref) {
  final service = SpeechService();
  ref.onDispose(service.dispose);
  return service;
});
