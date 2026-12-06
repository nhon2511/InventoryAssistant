import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:smart_wms/core/errors/exceptions.dart';
import 'package:smart_wms/core/network/nest_api_client.dart';

void main() {
  test('no session never sends a protected HTTP request', () async {
    var calls = 0;
    final client = MockClient((_) async {
      calls++;
      return http.Response('{}', 401);
    });
    addTearDown(client.close);
    final api = NestApiClient(client, () => null, baseUrl: 'https://unit.test');
    await expectLater(
      api.get('/api/v1/products'),
      throwsA(
        isA<ServerException>().having((e) => e.statusCode, 'status', 401),
      ),
    );
    expect(calls, 0);
  });
  test('a server 401 is returned once without automatic HTTP retry', () async {
    var calls = 0;
    final client = MockClient((_) async {
      calls++;
      return http.Response('{"message":"Authentication required"}', 401);
    });
    addTearDown(client.close);
    final api = NestApiClient(
      client,
      () => 'synthetic-token',
      baseUrl: 'https://unit.test',
    );
    await expectLater(
      api.get('/api/v1/products'),
      throwsA(
        isA<ServerException>().having((e) => e.statusCode, 'status', 401),
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 500));
    expect(calls, 1);
  });
  test(
    'configured URL reaches the API and forwards the session bearer token',
    () async {
      final client = MockClient((request) async {
        expect(request.url.toString(), 'http://localhost:3000/api/v1/products');
        expect(request.headers['Authorization'], 'Bearer synthetic-test-token');
        return http.Response('{"success":true,"data":[]}', 200);
      });
      addTearDown(client.close);
      final api = NestApiClient(
        client,
        () => 'synthetic-test-token',
        baseUrl: 'http://localhost:3000/api/v1',
      );
      expect(await api.get('/api/v1/products'), isEmpty);
    },
  );
  test(
    'the default client sends requests to the HTTPS build target',
    () async {
      const endpoint = String.fromEnvironment('NEST_API_BASE_URL');
      final configuredUri = Uri.parse(endpoint);
      const path = '/api/v1/products';
      final client = MockClient((request) async {
        expect(request.method, 'GET');
        expect(request.url.scheme, 'https');
        expect(request.url, configuredUri.replace(path: path));
        expect(request.headers['Authorization'], 'Bearer synthetic-test-token');
        return http.Response('{"success":true,"data":[]}', 200);
      });
      addTearDown(client.close);
      final api = NestApiClient(client, () => 'synthetic-test-token');

      expect(await api.get(path), isEmpty);
    },
    skip: !const String.fromEnvironment('NEST_API_BASE_URL')
        .startsWith('https://'),
  );
}
