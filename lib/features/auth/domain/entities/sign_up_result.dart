import 'package:smart_wms/features/auth/domain/entities/profile.dart';

sealed class SignUpResult {
  const SignUpResult();
}

class SignUpAuthenticated extends SignUpResult {
  const SignUpAuthenticated(this.profile);

  final Profile profile;
}

class SignUpConfirmationPending extends SignUpResult {
  const SignUpConfirmationPending(this.email);

  final String email;
}
