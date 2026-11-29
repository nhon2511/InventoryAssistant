import 'package:smart_wms/core/constants/app_constants.dart';
import 'package:smart_wms/core/enums/user_role.dart';
import 'package:smart_wms/core/errors/exceptions.dart';
import 'package:smart_wms/core/network/nest_api_client.dart';
import 'package:smart_wms/features/auth/data/models/profile_model.dart';
import 'package:smart_wms/features/auth/data/models/sign_up_outcome_model.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as supabase;

/// Remote data source for authentication using Supabase Auth & profiles table.
abstract class AuthRemoteDataSource {
  String? get currentUserId;

  Future<ProfileModel> signInWithEmail({
    required String email,
    required String password,
  });

  Future<SignUpOutcomeModel> signUpWithEmail({
    required String email,
    required String password,
    required String fullName,
    String? phoneNumber,
  });

  Future<void> signOut();

  Future<ProfileModel> getProfile(String userId);

  Stream<supabase.AuthState> get onAuthStateChange;
}

/// Implementation of [AuthRemoteDataSource] using Supabase SDK.
class AuthRemoteDataSourceImpl implements AuthRemoteDataSource {
  const AuthRemoteDataSourceImpl(this._client, this._nestApi);

  final supabase.SupabaseClient _client;
  final NestApiClient _nestApi;

  @override
  String? get currentUserId => _client.auth.currentUser?.id;

  @override
  Future<ProfileModel> signInWithEmail({
    required String email,
    required String password,
  }) async {
    try {
      final response = await _client.auth.signInWithPassword(
        email: email,
        password: password,
      );
      final userId = response.user?.id;
      if (userId == null) {
        throw const AuthException(message: 'Đăng nhập thất bại.');
      }
      return await getProfile(userId);
    } on supabase.AuthException catch (e) {
      throw AuthException(message: e.message, statusCode: 401);
    }
  }

  @override
  Future<SignUpOutcomeModel> signUpWithEmail({
    required String email,
    required String password,
    required String fullName,
    String? phoneNumber,
  }) async {
    try {
      final response = await _client.auth.signUp(
        email: email,
        password: password,
        data: {
          'full_name': fullName.trim(),
          if (phoneNumber != null && phoneNumber.trim().isNotEmpty)
            'phone_number': phoneNumber.trim(),
        },
      );
      final userId = response.user?.id;
      if (userId == null) {
        throw const AuthException(message: 'Đăng ký thất bại.');
      }

      // A database trigger provisions the profile and STAFF registry row in
      // the Auth user transaction. A null session means email confirmation is
      // still pending, so do not query RLS-protected profile data yet.
      if (response.session == null) {
        return const SignUpOutcomeModel.confirmationRequired();
      }

      return SignUpOutcomeModel.authenticated(await getProfile(userId));
    } on supabase.AuthException catch (e) {
      throw AuthException(message: e.message, statusCode: 400);
    } on supabase.PostgrestException catch (e) {
      throw ServerException(
        message: e.message,
        statusCode: int.tryParse(e.code ?? ''),
      );
    }
  }

  @override
  Future<void> signOut() async {
    try {
      await _client.auth.signOut();
    } on supabase.AuthException catch (e) {
      throw AuthException(message: e.message);
    }
  }

  @override
  Future<ProfileModel> getProfile(String userId) async {
    try {
      final data = await _client
          .from(AppConstants.profilesTable)
          .select()
          .eq('id', userId)
          .single();
      final profile = ProfileModel.fromJson(data);
      final authority = await _nestApi.get('/api/v1/auth/me/role');
      if (authority is! Map<String, dynamic> || authority['role'] is! String) {
        throw const ServerException(message: 'Vai trò tài khoản không hợp lệ.');
      }
      final role = authority['role'] as String;
      if (!UserRole.values.any((candidate) => candidate.dbValue == role)) {
        throw const ServerException(message: 'Vai trò tài khoản không hợp lệ.');
      }
      return ProfileModel(
        id: profile.id,
        fullName: profile.fullName,
        role: role,
        phoneNumber: profile.phoneNumber,
        createdAt: profile.createdAt,
      );
    } on supabase.PostgrestException catch (e) {
      throw ServerException(message: e.message);
    }
  }

  @override
  Stream<supabase.AuthState> get onAuthStateChange {
    return _client.auth.onAuthStateChange;
  }
}
