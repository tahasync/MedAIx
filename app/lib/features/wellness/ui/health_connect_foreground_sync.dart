import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/features.dart';
import '../../auth/providers/auth_providers.dart';
import '../data/health_connect_repository.dart';
import '../data/wellness_widget_service.dart';
import '../providers/health_connect_providers.dart';
import '../providers/wellness_providers.dart';

class HealthConnectForegroundSync extends ConsumerStatefulWidget {
  const HealthConnectForegroundSync({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<HealthConnectForegroundSync> createState() =>
      _HealthConnectForegroundSyncState();
}

class _HealthConnectForegroundSyncState
    extends ConsumerState<HealthConnectForegroundSync>
    with WidgetsBindingObserver {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _startIfEnabled());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _startIfEnabled();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      if (ref.read(authControllerProvider) != null) {
        unawaited(ref.read(wellnessProvider.notifier).refresh());
        ref.invalidate(wellnessWeekProvider);
      }
      unawaited(_syncIfEnabled());
    }
  }

  void _startIfEnabled() {
    if (!mounted) return;
    final bool enabled = ref.read(featuresProvider).healthConnect;
    if (!enabled) {
      _timer?.cancel();
      _timer = null;
      return;
    }
    _timer ??= Timer.periodic(
      HealthConnectRepository.minimumSyncInterval,
      (_) => unawaited(_syncIfEnabled()),
    );
    unawaited(_syncScheduleIfGranted());
    unawaited(_syncIfEnabled());
  }

  Future<void> _syncScheduleIfGranted() async {
    try {
      final HealthConnectRepository repository = ref.read(
        healthConnectRepositoryProvider,
      );
      final bool connected =
          await repository.status() == HealthConnectStatus.connected;
      final bool allowed =
          connected && await repository.hasBackgroundReadPermission();
      await WellnessWidgetService.scheduleHealthSync(allowed);
    } on Object {
      // The foreground sync remains available if scheduling is unavailable.
    }
  }

  Future<void> _syncIfEnabled() async {
    if (!mounted || !ref.read(featuresProvider).healthConnect) return;
    try {
      final bool changed = await ref
          .read(healthConnectRepositoryProvider)
          .syncIfDue();
      if (changed && mounted) {
        final String? userId = ref.read(authControllerProvider)?.userId;
        if (userId != null) {
          ref.invalidate(healthConnectSourceLabelProvider(userId));
        }
        ref.invalidate(wellnessProvider);
        ref.invalidate(wellnessWeekProvider);
      }
    } on Object {
      // This optional import retries during a later foreground interval.
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
