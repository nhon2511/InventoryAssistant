import 'package:flutter_test/flutter_test.dart';
import 'package:smart_wms/core/network/client_endpoint.dart';

void main() {
  test('accepts named HTTPS Auth and API endpoints in release', () {
    for (final url in [
      'https://project.supabase.co',
      'https://warehouse.example.com/api/v1',
    ]) {
      expect(parseClientEndpoint(url, requireHttps: true), Uri.parse(url));
    }
  });

  test(
    'rejects unset, local, test, insecure and ambiguous release endpoints',
    () {
      for (final url in [
        '',
        'https:///api/v1',
        'http://warehouse.example.com',
        'https://localhost',
        'https://auth.localhost.',
        'https://auth.local',
        'https://127.0.0.1',
        'https://[::1]',
        'https://10.0.2.2:3000',
        'https://api.example.test',
        'https://api.example.invalid',
        'https://account@warehouse.example.com',
        'https://warehouse.example.com?extra=1',
        'https://warehouse.example.com#fragment',
      ]) {
        expect(
          parseClientEndpoint(url, requireHttps: true),
          isNull,
          reason: url,
        );
      }
    },
  );

  test('keeps Local Auth and Android emulator transport in debug', () {
    for (final url in [
      'http://127.0.0.1:55421',
      'http://localhost:3000',
      'http://10.0.2.2:3000/api/v1',
    ]) {
      expect(parseClientEndpoint(url, requireHttps: false), Uri.parse(url));
    }
  });
}
