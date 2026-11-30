import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/features.dart';
import '../data/health_connect_repository.dart';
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
    if (state == AppLifecycleState.resumed) unawaited(_syncIfEnabled());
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
    unawaited(_syncIfEnabled());
  }

  Future<void> _syncIfEnabled() async {
    if (!mounted || !ref.read(featuresProvider).healthConnect) return;
    try {
      final bool changed = await ref
          .read(healthConnectRepositoryProvider)
          .syncIfDue();
      if (changed && mounted) {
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
