/// "More" tab (mockup `settings`): preferences, records, account, help.
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/features.dart';
import '../../../core/router.dart';
import '../../../core/update_checker.dart';
import '../../../core/widgets/widgets.dart';
import '../../../data/api/api_client.dart';
import '../../../data/repositories.dart';
import '../../../theme/app_theme.dart';
import '../../auth/data/auth_gateway.dart';
import '../../auth/providers/auth_providers.dart';
import '../../profile/providers/profile_providers.dart';
import '../../wellness/data/fasting_store.dart';
import '../../wellness/ui/health_connect_settings_card.dart';
import '../providers/settings_providers.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  static bool _accountDeletionInProgress = false;

  Future<void> _setFastingMode(
    BuildContext context,
    WidgetRef ref,
    bool enabled,
  ) async {
    final String? userId = ref.read(authControllerProvider)?.userId;
    if (userId == null) return;
    final FastingStore store = ref.read(fastingStoreProvider(userId));
    if (!enabled) {
      await store.savePreferences(enabled: false);
      ref.invalidate(fastingPreferencesProvider(userId));
      return;
    }
    final FastingPreferences saved = await store.readPreferences();
    if (!context.mounted) return;
    final ({int start, int end})? times =
        await showDialog<({int start, int end})>(
          context: context,
          builder: (_) => _FastingTimesDialog(
            initialStart: saved.startMinutes ?? 4 * 60 + 30,
            initialEnd: saved.endMinutes ?? 18 * 60 + 45,
          ),
        );
    if (times == null) return;
    await store.savePreferences(
      enabled: true,
      startMinutes: times.start,
      endMinutes: times.end,
    );
    ref.invalidate(fastingPreferencesProvider(userId));
  }

  Future<void> _signOut(BuildContext context, WidgetRef ref) async {
    final bool confirmed = await showConfirmSheet(
      context,
      title: 'Sign out of MedAIx?',
      body: 'Your reports stay saved on your account.',
      confirmLabel: 'Sign out',
      cancelLabel: 'Stay signed in',
    );
    if (!confirmed) return;
    await ref.read(authGatewayProvider).signOut();
  }

  Future<void> _deleteData(BuildContext context, WidgetRef ref) async {
    final bool confirmed = await showConfirmSheet(
      context,
      // DELETE /profile also removes the reports stored for this account.
      title: 'Delete your health details?',
      body:
          'This removes your profile details and all your reports from '
          'MedAIx. This can’t be undone. Your sign-in stays.',
      confirmLabel: 'Delete my data',
      cancelLabel: 'Keep my data',
      destructive: true,
    );
    if (!confirmed || !context.mounted) return;
    final bool ok = await ref.read(profileEditorProvider.notifier).delete();
    if (!context.mounted) return;
    showToast(
      context,
      ok
          ? 'Your details were deleted'
          : 'Couldn’t delete your details. Nothing was changed.',
    );
  }

  Future<void> _deleteAccount(BuildContext context, WidgetRef ref) async {
    final bool confirmed = await showConfirmSheet(
      context,
      title: 'Delete your MedAIx account?',
      body:
          'This permanently deletes your MedAIx profile, reports, wellness '
          'records, and sign-in. You will not be able to recover '
          'this account. Sign in again to confirm.',
      confirmLabel: 'Continue to verification',
      cancelLabel: 'Keep my account',
      destructive: true,
    );
    if (!confirmed || !context.mounted) return;
    if (_accountDeletionInProgress) return;
    _accountDeletionInProgress = true;

    try {
      final AuthGateway gateway = ref.read(authGatewayProvider);
      final ApiClient apiClient = ref.read(apiClientProvider);
      final ProfileEditor profileEditor = ref.read(
        profileEditorProvider.notifier,
      );
      final AuthController authController = ref.read(
        authControllerProvider.notifier,
      );
      String? password;
      if (gateway.deletionUsesPassword) {
        password = await _requestDeletionPassword(context);
        if (password == null || !context.mounted) return;
      }

      final AuthResult reauthenticated = await gateway
          .reauthenticateForDeletion(password: password);
      if (!context.mounted) return;
      if (!reauthenticated.ok) {
        showToast(
          context,
          reauthenticated.message ?? 'Could not verify your sign-in.',
        );
        return;
      }
      // The API client reads the token from AuthController, so publish the
      // force-refreshed token carrying the new Firebase auth_time first.
      authController.refreshSession();

      try {
        // Remove API rows first. Firebase account deletion is client-side, so
        // this app never needs a Firebase Admin credential.
        await apiClient.deleteAccount();
      } on ApiException catch (error) {
        if (context.mounted) showToast(context, error.message);
        return;
      } on Object {
        if (context.mounted) {
          showToast(
            context,
            'Could not delete your MedAIx data. Please try again.',
          );
        }
        return;
      }

      bool localCachesCleared = true;
      try {
        await profileEditor.clearLocalHealthData();
      } on Object {
        localCachesCleared = false;
      }
      final AuthResult deleted = await gateway.deleteCurrentAccount(
        password: password,
      );
      if (!deleted.ok) {
        // API data has already been removed. Sign out so later API requests
        // cannot recreate a blank server profile under the surviving UID.
        try {
          await authController.expireSession();
        } on Object {
          // Firebase deletion failure is already reported below.
        }
        if (!context.mounted) return;
        showToast(
          context,
          'Your MedAIx data was deleted, but the sign-in provider could not remove the '
          'account. You were signed out. ${deleted.message ?? 'Sign in to retry.'}'
          '${localCachesCleared ? '' : ' Some local cached data could not be cleared.'}',
        );
        return;
      }

      if (!context.mounted) return;
      await authController.expireSession();
      if (context.mounted) {
        showToast(
          context,
          localCachesCleared
              ? 'Your account and data were deleted.'
              : 'Your account was deleted, but some local cached data could not be cleared.',
        );
      }
    } finally {
      _accountDeletionInProgress = false;
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ThemeMode mode = ref.watch(themeModeProvider);
    final ThemeModeController theme = ref.read(themeModeProvider.notifier);
    final AsyncValue<bool> hapticsEnabled = ref.watch(hapticsEnabledProvider);
    final HapticsController haptics = ref.read(hapticsEnabledProvider.notifier);
    final bool followSystem = mode == ThemeMode.system;
    final FeatureFlags features = ref.watch(featuresProvider);
    final String? userId = ref.watch(authControllerProvider)?.userId;
    final FastingPreferences? fasting = userId == null
        ? null
        : ref.watch(fastingPreferencesProvider(userId)).valueOrNull;
    final String appVersion =
        ref.watch(installedVersionProvider).valueOrNull?.label ?? 'v0.1.4+5';
    final bool effectiveDark =
        mode == ThemeMode.dark ||
        (followSystem &&
            MediaQuery.platformBrightnessOf(context) == Brightness.dark);

    return AppScaffold(
      body: AppScreen(
        header: const ScreenHeader(title: 'Settings'),
        children: [
          const SectionTitle('Preferences', first: true),
          AppCard(
            child: ListRows(
              rows: [
                ListRow(
                  title: 'Reminders & notifications',
                  onTap: () => context.go(AppRoutes.reminders),
                ),
                ListRow(
                  title: 'Fasting mode',
                  subtitle: fasting?.enabled == true && fasting!.hasTimes
                      ? '${_formatClock(context, fasting.startMinutes!)} – ${_formatClock(context, fasting.endMinutes!)} · Tap row to edit times'
                      : 'Device only. Set your own start and end times.',
                  onTap: fasting?.enabled == true
                      ? () => unawaited(_setFastingMode(context, ref, true))
                      : null,
                  trailing: AppSwitch(
                    value: fasting?.enabled ?? false,
                    label: 'Fasting mode',
                    onChanged: (enabled) =>
                        unawaited(_setFastingMode(context, ref, enabled)),
                  ),
                ),
                ListRow(
                  title: 'Dark appearance',
                  dimmed: followSystem,
                  subtitle: followSystem
                      ? 'Turn off Follow system theme to choose manually.'
                      : null,
                  trailing: AppSwitch(
                    value: effectiveDark,
                    label: 'Dark appearance',
                    onChanged: followSystem ? null : theme.setDark,
                  ),
                ),
                ListRow(
                  title: 'Follow system theme',
                  trailing: AppSwitch(
                    value: followSystem,
                    label: 'Follow system theme',
                    onChanged: (on) => on
                        ? theme.setMode(ThemeMode.system)
                        : theme.setDark(effectiveDark),
                  ),
                ),
                ListRow(
                  title: 'Haptic feedback',
                  trailing: AppSwitch(
                    value: hapticsEnabled.valueOrNull ?? true,
                    label: 'Haptic feedback',
                    onChanged: (enabled) =>
                        unawaited(haptics.setEnabled(enabled)),
                  ),
                ),
              ],
            ),
          ),
          if (features.healthConnect) const HealthConnectSettingsCard(),
          if (features.share || features.doctorPortal) ...[
            const SectionTitle('Records'),
            AppCard(
              child: ListRows(
                rows: [
                  if (features.share)
                    ListRow(
                      title: 'Share with doctor',
                      onTap: () => context.go(AppRoutes.share),
                    ),
                  if (features.doctorPortal)
                    ListRow(
                      title: 'Doctor portal',
                      onTap: () => context.go(AppRoutes.doctorPortal),
                    ),
                ],
              ),
            ),
          ],
          const SectionTitle('Account'),
          AppCard(
            child: ListRows(
              rows: [
                ListRow(
                  title: 'Profile and health details',
                  onTap: () => context.go(AppRoutes.profile),
                ),
                if (features.dataExport)
                  ListRow(
                    title: 'Export my data',
                    onTap: () =>
                        showToast(context, 'Your data export is ready.'),
                  ),
                ListRow(title: 'Sign out', onTap: () => _signOut(context, ref)),
                ListRow(
                  title: 'Delete my data',
                  destructive: true,
                  trailing: const SizedBox.shrink(),
                  onTap: () => _deleteData(context, ref),
                ),
                if (!kUseFakeData)
                  ListRow(
                    title: 'Delete my account',
                    destructive: true,
                    trailing: const SizedBox.shrink(),
                    onTap: () => _deleteAccount(context, ref),
                  ),
              ],
            ),
          ),
          const SectionTitle('Help and support'),
          AppCard(
            child: ListRows(
              rows: [
                ListRow(
                  title: 'Frequently asked questions',
                  onTap: () => showInfoSheet(
                    context,
                    title: 'Frequently asked questions',
                    paragraphs: _faq(features),
                  ),
                ),
                ListRow(
                  title: 'Troubleshooting',
                  onTap: () => showInfoSheet(
                    context,
                    title: 'Troubleshooting',
                    paragraphs: _troubleshooting(features),
                  ),
                ),
                ListRow(
                  title: 'Contact support',
                  onTap: () => context.go(AppRoutes.support),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: AppSpace.xxl),
            child: Column(
              children: [
                Text(
                  'MedAIx $appVersion',
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: context.colors.muted),
                ),
                Wrap(
                  alignment: WrapAlignment.center,
                  children: [
                    _FooterLink(
                      label: 'Terms',
                      onPressed: () => context.go(AppRoutes.terms),
                    ),
                    _FooterLink(
                      label: 'Privacy',
                      onPressed: () => context.go(AppRoutes.privacy),
                    ),
                    _FooterLink(
                      label: 'Support',
                      onPressed: () => context.go(AppRoutes.support),
                    ),
                  ],
                ),
                const AppDisclaimer(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

Future<String?> _requestDeletionPassword(BuildContext context) async {
  final TextEditingController controller = TextEditingController();
  try {
    return await showDialog<String>(
      context: context,
      useRootNavigator: true,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('Confirm your password'),
        content: TextField(
          controller: controller,
          autofocus: true,
          obscureText: true,
          autocorrect: false,
          enableSuggestions: false,
          textInputAction: TextInputAction.done,
          onSubmitted: (String value) => Navigator.of(dialogContext).pop(value),
          decoration: const InputDecoration(labelText: 'Password'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(controller.text),
            child: const Text('Verify'),
          ),
        ],
      ),
    );
  } finally {
    controller.dispose();
  }
}

List<String> _faq(FeatureFlags features) => <String>[
  'MedAIx reads your lab reports and explains each value in plain language. '
      'It is not a diagnosis; always confirm anything that worries you with '
      'your doctor.',
  if (features.share)
    'Your reports and health details are stored on your account and are only '
        'shared when you create a time-limited code for a doctor.',
  if (features.reminders)
    'Reminders are delivered on this device only, so turning them on here '
        'does not affect your other devices.',
];

List<String> _troubleshooting(FeatureFlags features) => <String>[
  'If a report could not be read, retake the photo in good light with the '
      'whole page in frame. Nothing is saved until the values are found.',
  'If the app says you are offline, your changes are kept on the device and '
      'sync automatically when the connection returns.',
  'Signing out and back in refreshes your account data. Your reports stay '
      'saved on your account.',
  if (features.share)
    'A time-limited doctor code can be created from Share with doctor.',
  if (features.reminders)
    'Reminders are stored and delivered on this device only.',
];

class _FooterLink extends StatelessWidget {
  const _FooterLink({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: onPressed,
    style: TextButton.styleFrom(foregroundColor: context.colors.muted),
    child: Text(label),
  );
}

/// Bottom sheet with a title, one line of context and a confirm / cancel
/// pair. Returns true when confirmed.
Future<bool> showConfirmSheet(
  BuildContext context, {
  required String title,
  required String body,
  required String confirmLabel,
  required String cancelLabel,
  bool destructive = false,
}) async {
  final bool? result = await showModalBottomSheet<bool>(
    context: context,
    useRootNavigator: true,
    useSafeArea: true,
    sheetAnimationStyle: AnimationStyle(
      duration: AppMotion.of(context, AppMotion.normal),
      reverseDuration: AppMotion.of(context, AppMotion.normal),
    ),
    builder: (context) => _SheetFrame(
      title: title,
      children: [
        Text(
          body,
          style: Theme.of(
            context,
          ).textTheme.bodyMedium?.copyWith(color: context.colors.muted),
        ),
        const SizedBox(height: AppSpace.xl),
        if (destructive)
          _DangerButton(
            label: confirmLabel,
            onPressed: () {
              playHaptic(context, (haptics) => haptics.confirm());
              Navigator.of(context).pop(true);
            },
          )
        else
          PrimaryButton(
            label: confirmLabel,
            haptic: false,
            onPressed: () {
              playHaptic(context, (haptics) => haptics.confirm());
              Navigator.of(context).pop(true);
            },
          ),
        const SizedBox(height: AppSpace.xs),
        LinkButton(
          label: cancelLabel,
          onPressed: () => Navigator.of(context).pop(false),
        ),
      ],
    ),
  );
  return result ?? false;
}

/// Bottom sheet with a title and a few short paragraphs.
Future<void> showInfoSheet(
  BuildContext context, {
  required String title,
  required List<String> paragraphs,
}) {
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    useSafeArea: true,
    isScrollControlled: true,
    sheetAnimationStyle: AnimationStyle(
      duration: AppMotion.of(context, AppMotion.normal),
      reverseDuration: AppMotion.of(context, AppMotion.normal),
    ),
    builder: (context) => _SheetFrame(
      title: title,
      scrollable: true,
      children: [
        for (int i = 0; i < paragraphs.length; i++) ...[
          if (i > 0) const SizedBox(height: AppSpace.lg),
          Text(paragraphs[i], style: Theme.of(context).textTheme.bodyMedium),
        ],
        const SizedBox(height: AppSpace.xl),
        GhostButton(
          label: 'Got it',
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    ),
  );
}

class _SheetFrame extends StatelessWidget {
  const _SheetFrame({
    required this.title,
    required this.children,
    this.scrollable = false,
  });

  final String title;
  final List<Widget> children;
  final bool scrollable;

  @override
  Widget build(BuildContext context) {
    final Widget column = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(title, style: Theme.of(context).textTheme.titleLarge),
        ),
        const SizedBox(height: AppSpace.sm),
        ...children,
      ],
    );
    // The sheet's bottom edge is the screen's, so clear the gesture bar.
    final Widget body = Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpace.screen,
        0,
        AppSpace.screen,
        AppSpace.screen + MediaQuery.paddingOf(context).bottom,
      ),
      child: column,
    );
    if (!scrollable) return body;
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.8,
      ),
      child: SingleChildScrollView(child: body),
    );
  }
}

String _formatClock(BuildContext context, int minutes) {
  final TimeOfDay time = TimeOfDay(hour: minutes ~/ 60, minute: minutes % 60);
  return MaterialLocalizations.of(context).formatTimeOfDay(time);
}

class _FastingTimesDialog extends StatefulWidget {
  const _FastingTimesDialog({
    required this.initialStart,
    required this.initialEnd,
  });

  final int initialStart;
  final int initialEnd;

  @override
  State<_FastingTimesDialog> createState() => _FastingTimesDialogState();
}

class _FastingTimesDialogState extends State<_FastingTimesDialog> {
  late TimeOfDay _start;
  late TimeOfDay _end;
  String? _error;

  @override
  void initState() {
    super.initState();
    _start = TimeOfDay(
      hour: widget.initialStart ~/ 60,
      minute: widget.initialStart % 60,
    );
    _end = TimeOfDay(
      hour: widget.initialEnd ~/ 60,
      minute: widget.initialEnd % 60,
    );
  }

  Future<void> _pick(bool start) async {
    final TimeOfDay? value = await showTimePicker(
      context: context,
      initialTime: start ? _start : _end,
      helpText: start ? 'Choose start time' : 'Choose end time',
    );
    if (value == null || !mounted) return;
    setState(() {
      if (start) {
        _start = value;
      } else {
        _end = value;
      }
      _error = null;
    });
  }

  void _save() {
    final int start = _start.hour * 60 + _start.minute;
    final int end = _end.hour * 60 + _end.minute;
    if (start == end) {
      setState(() => _error = 'Choose two different times.');
      return;
    }
    Navigator.of(context).pop((start: start, end: end));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Set fasting times'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _TimePickerRow(
          label: 'Start time',
          time: _start,
          onTap: () => _pick(true),
        ),
        const SizedBox(height: 12),
        _TimePickerRow(
          label: 'End time',
          time: _end,
          onTap: () => _pick(false),
        ),
        const SizedBox(height: AppSpace.md),
        Align(
          alignment: Alignment.centerLeft,
          child: Text(
            'Fasting window: ${_durationLabel(_start, _end)}',
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
          ),
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: AppSpace.sm),
            child: Text(_error!, style: TextStyle(color: context.colors.error)),
          ),
      ],
    ),
    actions: [
      OutlinedButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Cancel'),
      ),
      const SizedBox(width: 12),
      FilledButton(
        style: FilledButton.styleFrom(
          backgroundColor: Brand.navy,
          foregroundColor: Brand.white,
        ),
        onPressed: _save,
        child: const Text('Save'),
      ),
    ],
  );
}

String _durationLabel(TimeOfDay start, TimeOfDay end) {
  final int startMinutes = start.hour * 60 + start.minute;
  final int endMinutes = end.hour * 60 + end.minute;
  final int duration = (endMinutes - startMinutes + 1440) % 1440;
  final int hours = duration ~/ 60;
  final int minutes = duration % 60;
  return minutes == 0 ? '$hours h' : '$hours h $minutes m';
}

class _TimePickerRow extends StatelessWidget {
  const _TimePickerRow({
    required this.label,
    required this.time,
    required this.onTap,
  });

  final String label;
  final TimeOfDay time;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: AppRadius.inputAll,
    child: Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpace.md,
        vertical: AppSpace.sm,
      ),
      decoration: BoxDecoration(
        border: Border.all(color: context.colors.hairline),
        borderRadius: AppRadius.inputAll,
      ),
      child: Row(
        children: [
          Icon(
            Icons.access_time,
            size: AppSize.icon,
            color: context.colors.muted,
          ),
          const SizedBox(width: AppSpace.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: context.colors.muted),
                ),
                Text(
                  MaterialLocalizations.of(context).formatTimeOfDay(time),
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ],
            ),
          ),
          Icon(
            Icons.chevron_right,
            size: AppSize.iconSmall,
            color: context.colors.muted,
          ),
        ],
      ),
    ),
  );
}

/// A [PrimaryButton] filled with the error colour, for the single
/// destructive confirmation in the app. Local because the kit's primary
/// button has no colour parameter.
class _DangerButton extends StatelessWidget {
  const _DangerButton({required this.label, required this.onPressed});

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return SizedBox(
      width: double.infinity,
      child: FilledButton(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: c.error,
          foregroundColor: c.onPrimary,
          minimumSize: const Size(AppSize.button, AppSize.button),
          shape: const RoundedRectangleBorder(
            borderRadius: AppRadius.buttonAll,
          ),
          textStyle: Theme.of(context).textTheme.labelLarge,
          elevation: 0,
        ),
        child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
    );
  }
}
