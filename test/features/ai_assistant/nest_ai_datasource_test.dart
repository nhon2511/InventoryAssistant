import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:smart_wms/core/errors/exceptions.dart';
import 'package:smart_wms/core/network/nest_api_client.dart';
import 'package:smart_wms/features/ai_assistant/data/datasources/nest_ai_remote_datasource.dart';

void main() {
  test('missing AI configuration is reported as failure', () async {
    final client = MockClient(
      (request) async => http.Response('{"message":"unavailable"}', 503),
    );
    addTearDown(client.close);
    final source = NestAiRemoteDataSource(
      NestApiClient(
        client,
        () => 'synthetic-token',
        baseUrl: 'http://localhost',
      ),
    );
    await expectLater(
      source.parseIntent('tồn kho'),
      throwsA(isA<AiException>().having((e) => e.statusCode, 'status', 503)),
    );
  });
  test('intent uses Nest envelope and session token', () async {
    final client = MockClient((request) async {
      expect(request.url.path, '/api/v1/ai/parse-intent');
      expect(request.headers['Authorization'], 'Bearer synthetic-token');
      return http.Response(
        '{"success":true,"data":{"intent":"query_stock","confidence":0.9,"entities":{}}}',
        200,
      );
    });
    addTearDown(client.close);
    final source = NestAiRemoteDataSource(
      NestApiClient(
        client,
        () => 'synthetic-token',
        baseUrl: 'http://localhost',
      ),
    );
    expect((await source.parseIntent('stock'))['intent'], 'query_stock');
  });
  test('draft preview never writes an order', () async {
    var calls = 0;
    final client = MockClient((request) async {
      calls++;
      return http.Response('', 500);
    });
    addTearDown(client.close);
    final source = NestAiRemoteDataSource(
      NestApiClient(client, () => 'synthetic-token'),
    );
    final preview = await source.createDraftOrder({
      'product_name': 'Demo',
      'quantity': '3',
      'type': 'OUTBOUND',
      'lot_number': 'LOT-DEMO',
      'expiry_date': '2031-06-15',
    });
    expect(preview['order_type'], 'outbound');
    expect(
      (preview['items'] as List).single,
      containsPair('lot_number', 'LOT-DEMO'),
    );
    expect(
      (preview['items'] as List).single,
      containsPair('expiry_date', '2031-06-15'),
    );
    expect(
      (await source.createDraftOrder({'quantity': '3'}))['order_type'],
      isEmpty,
    );
    expect(calls, 0);
  });
}
