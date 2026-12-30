/// Screen 1 of the questionnaire ("Create your account"): the answers live
/// here, in memory only, until the Neon session exists. They are then
/// handed to onboarding, which writes them to `/profile`, and cleared.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../profile/data/profile_repository.dart';
import '../../profile/providers/profile_form.dart';
import '../data/auth_gateway.dart';
import 'auth_providers.dart';

enum SignUpStage { form }

@immutable
class SignUpState {
  const SignUpState({
    this.stage = SignUpStage.form,
    this.name = '',
    this.email = '',
    this.password = '',
    this.dateOfBirth,
    this.dateOfBirthError,
    this.sexAtBirth,
    this.terms = false,
    this.healthData = false,
    this.pending = false,
    this.error,
    this.info,
  });

  final SignUpStage stage;
  final String name;
  final String email;
  final String password;

  /// Only ever a valid (18+) date; an under-age pick is not stored.
  final DateTime? dateOfBirth;
  final String? dateOfBirthError;
  final String? sexAtBirth;
  final bool terms;
  final bool healthData;
  final bool pending;

  /// Plain-language failure, already safe to show.
  final String? error;

  /// Plain-language confirmation ("We sent a new code…").
  final String? info;

  bool get nameValid => ProfileValidation.name(name) == null;
  bool get emailValid => ProfileValidation.email(email) == null;
  bool get passwordLongEnough => ProfileValidation.passwordLongEnough(password);
  bool get passwordHasUppercase =>
      ProfileValidation.passwordHasUppercase(password);
  bool get passwordHasLowercase =>
      ProfileValidation.passwordHasLowercase(password);
  bool get passwordHasNumber => ProfileValidation.passwordHasNumber(password);
  bool get passwordValid => ProfileValidation.password(password) == null;
  bool get dateOfBirthValid => dateOfBirth != null;
  bool get sexValid => ProfileValidation.sex(sexAtBirth) == null;
  bool get consentsValid => terms && healthData;

  /// The six required items of Screen 1.
  bool get canSubmit =>
      nameValid &&
      emailValid &&
      passwordValid &&
      dateOfBirthValid &&
      sexValid &&
      consentsValid;

  /// What `/profile` needs from this screen once the session exists.
  ProfileDraft toProfileDraft() => ProfileDraft(
    name: name.trim(),
    dateOfBirth: dateOfBirth,
    sexAtBirth: sexAtBirth,
    grantConsent: true,
  );

  SignUpState copyWith({
    SignUpStage? stage,
    String? name,
    String? email,
    String? password,
    DateTime? dateOfBirth,
    bool clearDateOfBirth = false,
    String? dateOfBirthError,
    bool clearDateOfBirthError = false,
    String? sexAtBirth,
    bool? terms,
    bool? healthData,
    bool? pending,
    String? error,
    bool clearError = false,
    String? info,
    bool clearInfo = false,
  }) {
    return SignUpState(
      stage: stage ?? this.stage,
      name: name ?? this.name,
      email: email ?? this.email,
      password: password ?? this.password,
      dateOfBirth: clearDateOfBirth ? null : (dateOfBirth ?? this.dateOfBirth),
      dateOfBirthError: clearDateOfBirthError
          ? null
          : (dateOfBirthError ?? this.dateOfBirthError),
      sexAtBirth: sexAtBirth ?? this.sexAtBirth,
      terms: terms ?? this.terms,
      healthData: healthData ?? this.healthData,
      pending: pending ?? this.pending,
      error: clearError ? null : (error ?? this.error),
      info: clearInfo ? null : (info ?? this.info),
    );
  }
}

class SignUpController extends Notifier<SignUpState> {
  @override
  SignUpState build() => const SignUpState();

  void reset() => state = const SignUpState();

  // ---- Screen 1 fields ----

  void setName(String value) => state = state.copyWith(name: value);

  void setEmail(String value) => state = state.copyWith(email: value.trim());

  void setPassword(String value) => state = state.copyWith(password: value);

  /// 1.4 — under 18 shows the spec's message and stores nothing.
  void setDateOfBirth(DateTime value, {DateTime? today}) {
    final DateTime date = DateTime(value.year, value.month, value.day);
    final String? error = ProfileValidation.dateOfBirth(date, today: today);
    if (error != null) {
      state = state.copyWith(clearDateOfBirth: true, dateOfBirthError: error);
      return;
    }
    state = state.copyWith(dateOfBirth: date, clearDateOfBirthError: true);
  }

  void setSexAtBirth(String value) => state = state.copyWith(sexAtBirth: value);

  void setTerms(bool value) => state = state.copyWith(terms: value);

  void setHealthData(bool value) => state = state.copyWith(healthData: value);

  // ---- Flow ----

  /// Creates a Neon email/password account and starts onboarding.
  Future<void> submit() async {
    if (!state.canSubmit || state.pending) return;
    state = state.copyWith(pending: true, clearError: true, clearInfo: true);
    final AuthResult result = await ref
        .read(authGatewayProvider)
        .signUp(
          email: state.email,
          password: state.password,
          name: state.name.trim(),
        );
    if (result.message != null) {
      state = state.copyWith(pending: false, error: result.message);
      return;
    }
    _handOff();
  }

  /// The session exists: pass the Screen 1 answers to onboarding (which
  /// saves them to `/profile`) and forget them here.
  void _handOff() {
    ref.read(signUpHandoffProvider.notifier).set(state.toProfileDraft());
    state = const SignUpState();
  }
}

final signUpProvider = NotifierProvider<SignUpController, SignUpState>(
  SignUpController.new,
);

/// The Screen 1 profile fields waiting to be written to `/profile` after a
/// fresh sign-up. Onboarding picks this up on its first build and clears it
/// once saved. Never persisted.
class SignUpHandoff extends Notifier<ProfileDraft?> {
  @override
  ProfileDraft? build() => null;

  void set(ProfileDraft draft) => state = draft;

  void clear() => state = null;
}

final signUpHandoffProvider = NotifierProvider<SignUpHandoff, ProfileDraft?>(
  SignUpHandoff.new,
);
