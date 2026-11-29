import 'package:smart_wms/features/auth/data/models/profile_model.dart';

class SignUpOutcomeModel {
  const SignUpOutcomeModel.authenticated(this.profile)
    : confirmationRequired = false;
  const SignUpOutcomeModel.confirmationRequired()
    : profile = null,
      confirmationRequired = true;

  final ProfileModel? profile;
  final bool confirmationRequired;
}
