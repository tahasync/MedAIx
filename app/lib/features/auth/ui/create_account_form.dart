/// Screen 1 of 3 — "Create your account" (questionnaire §Screen 1), shown
/// inside [SignInScreen] when the user switches to creating an account.
/// Six required items gate the CTA; then the 6-digit email code step.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/widgets.dart';
import '../../../theme/app_theme.dart';
import '../../profile/providers/profile_form.dart';
import '../../profile/ui/profile_fields.dart';
import '../providers/sign_up_providers.dart';
import 'auth_presentation.dart';

class CreateAccountForm extends ConsumerWidget {
  const CreateAccountForm({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final SignUpState s = ref.watch(signUpProvider);
    return _FormStep(key: const ValueKey('form'), state: s);
  }
}

// ---------------------------------------------------------------------------
// The form
// ---------------------------------------------------------------------------

class _FormStep extends ConsumerStatefulWidget {
  const _FormStep({super.key, required this.state});

  final SignUpState state;

  @override
  ConsumerState<_FormStep> createState() => _FormStepState();
}

class _FormStepState extends ConsumerState<_FormStep> {
  late final TextEditingController _name = TextEditingController(
    text: widget.state.name,
  );
  late final TextEditingController _email = TextEditingController(
    text: widget.state.email,
  );
  late final TextEditingController _password = TextEditingController(
    text: widget.state.password,
  );
  final TextEditingController _confirm = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  bool _hidePassword = true;
  bool _hideConfirm = true;
  bool _healthStep = false;
  SignUpController get _n => ref.read(signUpProvider.notifier);

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  void _next() {
    final s = widget.state;
    if (!(_formKey.currentState?.validate() ?? false) ||
        !s.passwordValid ||
        _confirm.text != _password.text) {
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => _healthStep = true);
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.state;
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppCard(
          depth: ClayDepth.raised,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const AuthCardHeader(creatingAccount: true),
              const SizedBox(height: AppSpace.lg),
              Semantics(
                header: true,
                child: Text(
                  _healthStep
                      ? 'Step 2 of 2 — Health details & consent'
                      : 'Step 1 of 2 — Account details',
                  style: text.titleSmall,
                ),
              ),
              const SizedBox(height: AppSpace.sm),
              LinearProgressIndicator(value: _healthStep ? 1 : 0.5),
              const SizedBox(height: AppSpace.xl),
              if (!_healthStep)
                Form(
                  key: _formKey,
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  child: AutofillGroup(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        TextFormField(
                          key: const Key('signup-name'),
                          controller: _name,
                          enabled: !s.pending,
                          textCapitalization: TextCapitalization.words,
                          textInputAction: TextInputAction.next,
                          autofillHints: const [AutofillHints.name],
                          validator: ProfileValidation.name,
                          onChanged: _n.setName,
                          decoration: const InputDecoration(
                            labelText: 'Full name',
                            prefixIcon: Icon(LucideIcons.user),
                            errorMaxLines: 2,
                          ),
                        ),
                        const SizedBox(height: AppSpace.lg),
                        TextFormField(
                          key: const Key('signup-email'),
                          controller: _email,
                          enabled: !s.pending,
                          keyboardType: TextInputType.emailAddress,
                          textInputAction: TextInputAction.next,
                          autocorrect: false,
                          autofillHints: const [AutofillHints.email],
                          validator: ProfileValidation.email,
                          onChanged: _n.setEmail,
                          decoration: const InputDecoration(
                            labelText: 'Email',
                            prefixIcon: Icon(LucideIcons.mail),
                            errorMaxLines: 2,
                          ),
                        ),
                        const SizedBox(height: AppSpace.lg),
                        TextFormField(
                          key: const Key('signup-password'),
                          controller: _password,
                          enabled: !s.pending,
                          obscureText: _hidePassword,
                          textInputAction: TextInputAction.next,
                          autofillHints: const [AutofillHints.newPassword],
                          validator: (_) => s.passwordValid
                              ? null
                              : 'Meet the password requirements below.',
                          onChanged: (value) {
                            _n.setPassword(value);
                            setState(() {});
                          },
                          decoration: InputDecoration(
                            labelText: 'Create a password',
                            prefixIcon: const Icon(LucideIcons.lock),
                            suffixIcon: IconButton(
                              tooltip: _hidePassword
                                  ? 'Show password'
                                  : 'Hide password',
                              onPressed: () => setState(
                                () => _hidePassword = !_hidePassword,
                              ),
                              icon: Icon(
                                _hidePassword
                                    ? LucideIcons.eye
                                    : LucideIcons.eyeOff,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: AppSpace.sm),
                        _PasswordChecklist(state: s),
                        const SizedBox(height: AppSpace.lg),
                        TextFormField(
                          key: const Key('signup-confirm-password'),
                          controller: _confirm,
                          enabled: !s.pending,
                          obscureText: _hideConfirm,
                          textInputAction: TextInputAction.done,
                          validator: (v) =>
                              v == _password.text && (v ?? '').isNotEmpty
                              ? null
                              : 'Passwords must match.',
                          onChanged: (_) => setState(() {}),
                          decoration: InputDecoration(
                            labelText: 'Confirm password',
                            suffixIcon: IconButton(
                              tooltip: _hideConfirm
                                  ? 'Show confirmation'
                                  : 'Hide confirmation',
                              onPressed: () =>
                                  setState(() => _hideConfirm = !_hideConfirm),
                              icon: Icon(
                                _hideConfirm
                                    ? LucideIcons.eye
                                    : LucideIcons.eyeOff,
                              ),
                            ),
                          ),
                        ),
                        if (_confirm.text.isNotEmpty)
                          Text(
                            _confirm.text == _password.text
                                ? 'Passwords match'
                                : 'Passwords do not match',
                            style: text.bodySmall?.copyWith(
                              color: _confirm.text == _password.text
                                  ? context.colors.ok
                                  : context.colors.error,
                            ),
                          ),
                        const SizedBox(height: AppSpace.xl),
                        MorphingAuthButton(
                          key: const Key('signup-next'),
                          label: 'Continue',
                          loading: false,
                          onPressed: _next,
                        ),
                      ],
                    ),
                  ),
                )
              else ...[
                DateOfBirthField(
                  key: const Key('signup-dob'),
                  value: s.dateOfBirth,
                  enabled: !s.pending,
                  errorText: s.dateOfBirthError,
                  onChanged: _n.setDateOfBirth,
                ),
                SexAtBirthField(
                  value: s.sexAtBirth,
                  enabled: !s.pending,
                  onChanged: _n.setSexAtBirth,
                ),
                const SectionTitle('Consent'),
                ConsentSwitches(
                  terms: s.terms,
                  healthData: s.healthData,
                  enabled: !s.pending,
                  onTermsChanged: _n.setTerms,
                  onHealthDataChanged: _n.setHealthData,
                ),
                const SizedBox(height: AppSpace.xl),
                MorphingAuthButton(
                  label: 'Create account',
                  loading: s.pending,
                  onPressed: s.canSubmit && !s.pending ? _n.submit : null,
                ),
                if (!s.canSubmit) ...[
                  const SizedBox(height: AppSpace.md),
                  Text(
                    'Fill in every field and turn on both switches to continue.',
                    style: text.bodySmall?.copyWith(
                      color: context.colors.muted,
                    ),
                  ),
                ],
                LinkButton(
                  label: 'Back',
                  onPressed: s.pending
                      ? null
                      : () => setState(() => _healthStep = false),
                ),
              ],
            ],
          ),
        ),
        if (s.error != null) ...[
          const SizedBox(height: AppSpace.lg),
          _InlineError(message: authRecoveryMessage(s.error!)),
        ],
      ],
    );
  }
}

/// Neon Managed Auth's app password policy, shown as checks while typing.
class _PasswordChecklist extends StatelessWidget {
  const _PasswordChecklist({required this.state});

  final SignUpState state;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            for (int i = 0; i < 4; i++) ...[
              if (i > 0) const SizedBox(width: 4),
              Expanded(
                child: Container(
                  height: 4,
                  decoration: BoxDecoration(
                    color:
                        i <
                            [
                              state.passwordLongEnough,
                              state.passwordHasUppercase,
                              state.passwordHasLowercase,
                              state.passwordHasNumber,
                            ].where((v) => v).length
                        ? context.colors.ok
                        : context.colors.outlineStrong,
                    borderRadius: AppRadius.pill,
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: AppSpace.xs),
        _Requirement(
          met: state.passwordLongEnough,
          text: '10 or more characters',
        ),
        _Requirement(
          met: state.passwordHasUppercase,
          text: 'At least one uppercase letter',
        ),
        _Requirement(
          met: state.passwordHasLowercase,
          text: 'At least one lowercase letter',
        ),
        _Requirement(met: state.passwordHasNumber, text: 'At least one number'),
      ],
    );
  }
}

class _Requirement extends StatelessWidget {
  const _Requirement({required this.met, required this.text});

  final bool met;
  final String text;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final Color fg = met ? c.ok : c.muted;
    return Semantics(
      label: '$text: ${met ? 'done' : 'not yet'}',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpace.xxs),
        child: Row(
          children: [
            Icon(
              met ? LucideIcons.circleCheck : LucideIcons.circle,
              size: AppSize.iconTiny,
              color: fg,
            ),
            const SizedBox(width: AppSpace.sm),
            Expanded(
              child: Text(
                text,
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: fg),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Error tag + plain-language body, shown under the card.
class _InlineError extends StatelessWidget {
  const _InlineError({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      liveRegion: true,
      container: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CardTag(
              icon: LucideIcons.triangleAlert,
              label: 'Couldn’t continue',
              color: c.error,
            ),
            Text(message, style: Theme.of(context).textTheme.bodyMedium),
          ],
        ),
      ),
    );
  }
}
