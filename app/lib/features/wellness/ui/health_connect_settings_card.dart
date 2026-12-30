import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/widgets.dart';
import '../../../theme/app_theme.dart';
import '../../auth/providers/auth_providers.dart';
import '../data/health_connect_repository.dart';
import '../data/wellness_widget_service.dart';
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
    try {
      final HealthConnectStatus status = await ref
          .read(healthConnectRepositoryProvider)
          .status();
      if (mounted) setState(() => _status = status);
    } on Object {
      if (mounted) setState(() => _status = HealthConnectStatus.unavailable);
    }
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
          final bool backgroundAllowed = await repository
              .requestBackgroundReadPermission();
          await WellnessWidgetService.scheduleHealthSync(backgroundAllowed);
          final String? userId = ref.read(authControllerProvider)?.userId;
          if (userId != null) {
            ref.invalidate(healthConnectSourceLabelProvider(userId));
          }
          ref.invalidate(wellnessProvider);
          ref.invalidate(wellnessWeekProvider);
        } else if (status == HealthConnectStatus.installRequired) {
          showToast(context, 'Install or update Health Connect to continue.');
        } else if (status == HealthConnectStatus.permissionDenied) {
          showToast(context, 'Health access was not granted.');
        } else if (status == HealthConnectStatus.unavailable ||
            status == HealthConnectStatus.unsupported) {
          showToast(context, 'Health Connect is not available on this device.');
        }
      } else {
        await WellnessWidgetService.scheduleHealthSync(false);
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

  Future<void> _deleteImportedHealth() async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('Delete imported Health Connect data?'),
        content: const Text(
          'This removes imported steps, sleep and workouts. Other wellness '
          'entries stay saved.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Keep data'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Delete imported data'),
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
      if (mounted) {
        showToast(context, 'Imported Health Connect data was deleted.');
      }
    } on Object {
      if (mounted) showToast(context, 'Could not delete imported data.');
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool connected = _status == HealthConnectStatus.connected;
    final String? userId = ref.watch(authControllerProvider)?.userId;
    final String? sourceLabel = userId == null
        ? null
        : ref.watch(healthConnectSourceLabelProvider(userId)).valueOrNull;
    final String statusText = switch (_status) {
      HealthConnectStatus.connected => 'Connected',
      HealthConnectStatus.disconnected => 'Not connected',
      HealthConnectStatus.permissionDenied => 'Health access not granted',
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
              ListRows(
                rows: [
                  ListRow(
                    title: statusText,
                    subtitle: 'Read steps, sleep and workouts',
                    trailing: AppSwitch(
                      value: connected,
                      label: 'Connect Health Connect',
                      onChanged: _working ? null : _toggle,
                    ),
                  ),
                  if (connected && sourceLabel != null)
                    ListRow(
                      title: sourceLabel,
                      subtitle: 'Latest synced source',
                    ),
                  if (_status == HealthConnectStatus.installRequired)
                    ListRow(
                      title: 'Install or update Health Connect',
                      onTap: _working ? null : _install,
                    ),
                  ListRow(
                    title: 'Delete imported Health Connect data',
                    onTap: _working ? null : _deleteImportedHealth,
                  ),
                ],
              ),
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: const Text('How Health Connect sync works'),
                children: [
                  Text(
                    'Import steps, sleep and workouts from Health Connect. '
                    'Connect a Galaxy Watch, Pixel Watch, Fitbit or Garmin through '
                    'Health Connect. Background sync runs when Health Connect allows it.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: context.colors.muted,
                    ),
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
