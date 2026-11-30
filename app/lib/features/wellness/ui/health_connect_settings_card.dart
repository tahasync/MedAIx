import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/widgets.dart';
import '../../../theme/app_theme.dart';
import '../data/health_connect_repository.dart';
import '../providers/health_connect_providers.dart';
import '../providers/wellness_providers.dart';

class HealthConnectSettingsCard extends ConsumerStatefulWidget {
  const HealthConnectSettingsCard({super.key});

  @override
  ConsumerState<HealthConnectSettingsCard> createState() =>
      _HealthConnectSettingsCardState();
}

class _HealthConnectSettingsCardState
    extends ConsumerState<HealthConnectSettingsCard> {
  HealthConnectStatus _status = HealthConnectStatus.disconnected;
  bool _working = false;

  @override
  void initState() {
    super.initState();
    unawaited(_refresh());
  }

  Future<void> _refresh() async {
    final HealthConnectStatus status = await ref
        .read(healthConnectRepositoryProvider)
        .status();
    if (mounted) setState(() => _status = status);
  }

  Future<void> _toggle(bool enabled) async {
    if (_working) return;
    setState(() => _working = true);
    try {
      final HealthConnectRepository repository = ref.read(
        healthConnectRepositoryProvider,
      );
      if (enabled) {
        final HealthConnectStatus status = await repository.connect();
        if (!mounted) return;
        setState(() => _status = status);
        if (status == HealthConnectStatus.connected) {
          ref.invalidate(wellnessProvider);
          ref.invalidate(wellnessWeekProvider);
        } else if (status == HealthConnectStatus.installRequired) {
          showToast(context, 'Install or update Health Connect to continue.');
        } else if (status == HealthConnectStatus.permissionDenied) {
          showToast(context, 'Step access was not granted.');
        } else if (status == HealthConnectStatus.unavailable ||
            status == HealthConnectStatus.unsupported) {
          showToast(context, 'Health Connect is not available on this device.');
        }
      } else {
        await repository.disconnect();
        if (!mounted) return;
        setState(() => _status = HealthConnectStatus.disconnected);
      }
    } on Object {
      if (mounted) showToast(context, 'Could not update Health Connect.');
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _install() async {
    if (_working) return;
    setState(() => _working = true);
    try {
      await ref
          .read(healthConnectRepositoryProvider)
          .installOrUpdateHealthConnect();
    } on Object {
      if (mounted) showToast(context, 'Could not open Health Connect setup.');
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _deleteImportedSteps() async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('Delete imported steps?'),
        content: const Text(
          'This removes step totals imported from Health Connect from your '
          'MedAIx wellness history. Other wellness entries stay saved.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Keep steps'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Delete imported steps'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted || _working) return;
    setState(() => _working = true);
    try {
      await ref.read(healthConnectRepositoryProvider).deleteImportedSteps();
      ref.invalidate(wellnessProvider);
      ref.invalidate(wellnessWeekProvider);
      if (mounted) showToast(context, 'Imported steps were deleted.');
    } on Object {
      if (mounted) showToast(context, 'Could not delete imported steps.');
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool connected = _status == HealthConnectStatus.connected;
    final String statusText = switch (_status) {
      HealthConnectStatus.connected => 'Connected',
      HealthConnectStatus.disconnected => 'Not connected',
      HealthConnectStatus.permissionDenied => 'Step access not granted',
      HealthConnectStatus.installRequired => 'Health Connect needs an update',
      HealthConnectStatus.unavailable => 'Unavailable on this device',
      HealthConnectStatus.unsupported => 'Not supported on this device',
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionTitle('Health Connect'),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Import daily step totals only. MedAIx reads steps from Health '
                'Connect while the app is open.',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: AppSpace.md),
              ListRows(
                rows: [
                  ListRow(
                    title: statusText,
                    subtitle: 'Read steps only',
                    trailing: AppSwitch(
                      value: connected,
                      label: 'Connect Health Connect',
                      onChanged: _working ? null : _toggle,
                    ),
                  ),
                  if (_status == HealthConnectStatus.installRequired)
                    ListRow(
                      title: 'Install or update Health Connect',
                      onTap: _working ? null : _install,
                    ),
                  ListRow(
                    title: 'Delete imported steps',
                    onTap: _working ? null : _deleteImportedSteps,
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}
