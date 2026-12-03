import 'package:smart_wms/core/errors/exceptions.dart';
import 'package:smart_wms/core/network/nest_api_client.dart';
import 'package:smart_wms/features/ai_assistant/data/datasources/ai_remote_datasource.dart';

/// Nest handles authentication, AI credentials and catalog access server-side.
class NestAiRemoteDataSource implements AiRemoteDataSource {
  const NestAiRemoteDataSource(this.api);
  final NestApiClient api;
  Future<Map<String, dynamic>> _post(
    String path,
    Map<String, dynamic> body,
  ) async {
    try {
      final data = await api.post('/api/v1/ai/$path', body);
      if (data is! Map<String, dynamic>) throw const FormatException();
      return data;
    } on ServerException catch (e) {
      throw AiException(message: e.message, statusCode: e.statusCode);
    } on FormatException {
      throw const AiException(
        message: 'Phản hồi AI không hợp lệ.',
        statusCode: 502,
      );
    }
  }

  @override
  Future<Map<String, dynamic>> parseIntent(String userText) async {
    final data = await _post('parse-intent', {'text': userText});
    if (data['intent'] is! String ||
        data['confidence'] is! num ||
        data['entities'] is! Map<String, dynamic>) {
      throw const AiException(
        message: 'Phản hồi AI không hợp lệ.',
        statusCode: 502,
      );
    }
    return data;
  }

  @override
  Future<String> queryStock(Map<String, String> entities) async {
    final data = await _post('query-stock', {
      for (final key in ['product_name', 'sku', 'location'])
        if (entities.containsKey(key)) key: entities[key],
    });
    if (data['answer'] is! String) {
      throw const AiException(
        message: 'Phản hồi AI không hợp lệ.',
        statusCode: 502,
      );
    }
    return data['answer'] as String;
  }

  @override
  Future<Map<String, dynamic>> createDraftOrder(
    Map<String, String> entities,
  ) async {
    // This contract is a human-reviewed preview. Persist only through the order form.
    return {
      'order_type': (entities['type'] ?? '').toLowerCase(),
      'items': [
        {
          'product_name': entities['product_name'] ?? '',
          'sku': entities['sku'],
          'quantity': int.tryParse(entities['quantity'] ?? '') ?? 0,
          'location': entities['location'],
          'lot_number': entities['lot_number'],
          'expiry_date': entities['expiry_date'],
        },
      ],
      'note': 'Đề xuất AI; cần kiểm tra trước khi tạo phiếu.',
    };
  }
}
