import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/repositories.dart';
import '../../auth/providers/auth_providers.dart';
import '../data/health_connect_repository.dart';

final healthConnectBridgeProvider = Provider<HealthConnectBridge>(
  (ref) => HealthPackageBridge(),
);

final importedStepsApiProvider = Provider<ImportedStepsApi>(
  (ref) => ApiImportedStepsApi(ref.watch(apiClientProvider)),
);

final healthConnectRepositoryProvider = Provider<HealthConnectRepository>((
  ref,
) {
  final String userId =
      ref.watch(authControllerProvider)?.userId ?? 'signed-out';
  return HealthConnectRepository(
    userId: userId,
    bridge: ref.watch(healthConnectBridgeProvider),
    api: ref.watch(importedStepsApiProvider),
  );
});

final healthConnectSourceLabelProvider = FutureProvider.family<String?, String>(
  (ref, userId) => kIsWeb || !Platform.isAndroid
      ? Future<String?>.value(null)
      : SharedPreferencesHealthConnectStore().sourceLabel(userId),
);

/// The most recent sync attempt recorded by Health Connect on this device.
final healthConnectLastSyncAttemptProvider =
    FutureProvider.family<DateTime?, String>(
      (ref, userId) => kIsWeb || !Platform.isAndroid
          ? Future<DateTime?>.value(null)
          : SharedPreferencesHealthConnectStore().lastSyncAttempt(userId),
    );
