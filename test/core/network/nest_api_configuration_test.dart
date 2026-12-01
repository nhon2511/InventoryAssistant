import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:smart_wms/core/network/nest_api_client.dart';

void main() {
  test('configured URL reaches the API and forwards the session bearer token', () async {
    final client = MockClient((request) async {
      expect(request.url.toString(), 'http://localhost:3000/api/v1/products');
      expect(request.headers['Authorization'], 'Bearer synthetic-test-token');
      return http.Response('{"success":true,"data":[]}', 200);
    });
    addTearDown(client.close);
    final api = NestApiClient(client, () => 'synthetic-test-token',
        baseUrl: 'http://localhost:3000/api/v1');
    expect(await api.get('/api/v1/products'), isEmpty);
  });
  test('canonical build variable configures the default API client', () {
    final client = http.Client();
    addTearDown(client.close);
    expect(NestApiClient(client, () => null).baseUrl,
        const String.fromEnvironment('NEST_API_BASE_URL'));
  }, skip: !const bool.hasEnvironment('NEST_API_BASE_URL'));
}
