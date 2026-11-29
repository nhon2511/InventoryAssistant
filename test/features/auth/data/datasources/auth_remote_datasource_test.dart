import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:smart_wms/core/network/nest_api_client.dart';
import 'package:smart_wms/features/auth/data/datasources/auth_remote_datasource.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as supabase;

class _MockSupabaseClient extends Mock implements supabase.SupabaseClient {}

class _MockGoTrueClient extends Mock implements supabase.GoTrueClient {}

class _MockSupabaseQueryBuilder extends Mock
    implements supabase.SupabaseQueryBuilder {}

class _MockNestApiClient extends Mock implements NestApiClient {}

void main() {
  late _MockSupabaseClient client;
  late _MockGoTrueClient auth;
  late _MockSupabaseQueryBuilder queryBuilder;
  late _MockNestApiClient nestApi;
  late AuthRemoteDataSourceImpl dataSource;

  setUp(() {
    client = _MockSupabaseClient();
    auth = _MockGoTrueClient();
    queryBuilder = _MockSupabaseQueryBuilder();
    nestApi = _MockNestApiClient();

    when(() => client.auth).thenReturn(auth);
    when(() => client.from(any())).thenAnswer((_) => queryBuilder);
    dataSource = AuthRemoteDataSourceImpl(client, nestApi);
  });

  group('signUpWithEmail', () {
    test(
      'sends only display metadata and handles pending email confirmation',
      () async {
        final response = supabase.AuthResponse(
          user: const supabase.User(
            id: 'user-123',
            appMetadata: {},
            userMetadata: {},
            aud: 'authenticated',
            createdAt: '2026-01-01',
          ),
        );
        when(
          () => auth.signUp(
            email: 'test@example.com',
            password: 'password123',
            data: const {'full_name': 'Test User', 'phone_number': '555-0100'},
          ),
        ).thenAnswer((_) async => response);

        final outcome = await dataSource.signUpWithEmail(
          email: 'test@example.com',
          password: 'password123',
          fullName: ' Test User ',
          phoneNumber: ' 555-0100 ',
        );

        expect(outcome.confirmationRequired, isTrue);
        expect(outcome.profile, isNull);
        verify(
          () => auth.signUp(
            email: 'test@example.com',
            password: 'password123',
            data: const {'full_name': 'Test User', 'phone_number': '555-0100'},
          ),
        ).called(1);
        verifyNever(() => queryBuilder.insert(any()));
        verifyNever(() => nestApi.get(any()));
      },
    );

    test(
      'omits blank phone metadata and never accepts a client role',
      () async {
        final response = supabase.AuthResponse(
          user: const supabase.User(
            id: 'user-123',
            appMetadata: {},
            userMetadata: {},
            aud: 'authenticated',
            createdAt: '2026-01-01',
          ),
        );
        when(
          () => auth.signUp(
            email: 'test@example.com',
            password: 'password123',
            data: const {'full_name': 'Test User'},
          ),
        ).thenAnswer((_) async => response);

        await dataSource.signUpWithEmail(
          email: 'test@example.com',
          password: 'password123',
          fullName: 'Test User',
          phoneNumber: '  ',
        );

        verify(
          () => auth.signUp(
            email: 'test@example.com',
            password: 'password123',
            data: const {'full_name': 'Test User'},
          ),
        ).called(1);
        verifyNever(() => queryBuilder.insert(any()));
      },
    );
  });
}
