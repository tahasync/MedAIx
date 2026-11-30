import 'dart:io';

import 'package:flutter/services.dart';
import 'package:health/health.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../data/api/api_client.dart';

enum HealthConnectAvailability {
  available,
  installRequired,
  unavailable,
  unsupported,
}

enum HealthConnectStatus {
  connected,
  disconnected,
  permissionDenied,
  installRequired,
  unavailable,
  unsupported,
}

abstract interface class HealthConnectBridge {
  Future<HealthConnectAvailability> checkAvailability();

  Future<bool> hasStepsReadPermission();

  Future<bool> requestStepsReadPermission();

  Future<int> readStepsTotal(DateTime start, DateTime end);

  Future<void> revokePermissions();

  Future<void> installOrUpdateHealthConnect();
}

abstract interface class ImportedStepsApi {
  Future<void> replaceImportedSteps({
    required String day,
    required int steps,
    required int timezoneOffsetMinutes,
  });

  Future<int> deleteImportedSteps();
}

abstract interface class HealthConnectLocalStore {
  Future<bool> isEnabled(String userId);

  Future<void> setEnabled(String userId, bool value);

  Future<DateTime?> lastSyncAttempt(String userId);

  Future<void> setLastSyncAttempt(String userId, DateTime value);
}

class SharedPreferencesHealthConnectStore implements HealthConnectLocalStore {
  SharedPreferencesHealthConnectStore([SharedPreferencesAsync? preferences])
    : _preferences = preferences ?? SharedPreferencesAsync();

  final SharedPreferencesAsync _preferences;

  String _prefix(String userId) => 'wellness.v1.$userId.health-connect.';

  @override
  Future<bool> isEnabled(String userId) async =>
      await _preferences.getBool('${_prefix(userId)}enabled') ?? false;

  @override
  Future<void> setEnabled(String userId, bool value) =>
      _preferences.setBool('${_prefix(userId)}enabled', value);

  @override
  Future<DateTime?> lastSyncAttempt(String userId) async {
    final String? value = await _preferences.getString(
      '${_prefix(userId)}last-sync',
    );
    return value == null ? null : DateTime.tryParse(value)?.toUtc();
  }

  @override
  Future<void> setLastSyncAttempt(String userId, DateTime value) =>
      _preferences.setString(
        '${_prefix(userId)}last-sync',
        value.toUtc().toIso8601String(),
      );
}

class HealthConnectRepository {
  HealthConnectRepository({
    required this.userId,
    required this.bridge,
    required this.api,
    HealthConnectLocalStore? store,
    DateTime Function()? clock,
  }) : store = store ?? SharedPreferencesHealthConnectStore(),
       clock = clock ?? DateTime.now;

  static const Duration minimumSyncInterval = Duration(minutes: 5);

  final String userId;
  final HealthConnectBridge bridge;
  final ImportedStepsApi api;
  final HealthConnectLocalStore store;
  final DateTime Function() clock;

  Future<HealthConnectStatus> status() async {
    final HealthConnectAvailability availability = await bridge
        .checkAvailability();
    if (availability == HealthConnectAvailability.installRequired) {
      return HealthConnectStatus.installRequired;
    }
    if (availability == HealthConnectAvailability.unavailable) {
      return HealthConnectStatus.unavailable;
    }
    if (availability == HealthConnectAvailability.unsupported) {
      return HealthConnectStatus.unsupported;
    }
    if (!await store.isEnabled(userId)) return HealthConnectStatus.disconnected;
    if (!await bridge.hasStepsReadPermission()) {
      await store.setEnabled(userId, false);
      return HealthConnectStatus.disconnected;
    }
    return HealthConnectStatus.connected;
  }

  Future<HealthConnectStatus> connect() async {
    final HealthConnectAvailability availability = await bridge
        .checkAvailability();
    if (availability == HealthConnectAvailability.installRequired) {
      return HealthConnectStatus.installRequired;
    }
    if (availability == HealthConnectAvailability.unavailable) {
      return HealthConnectStatus.unavailable;
    }
    if (availability == HealthConnectAvailability.unsupported) {
      return HealthConnectStatus.unsupported;
    }

    bool granted = await bridge.hasStepsReadPermission();
    if (!granted) granted = await bridge.requestStepsReadPermission();
    if (!granted || !await bridge.hasStepsReadPermission()) {
      await store.setEnabled(userId, false);
      return HealthConnectStatus.permissionDenied;
    }

    await store.setEnabled(userId, true);
    await syncIfDue();
    return HealthConnectStatus.connected;
  }

  Future<void> installOrUpdateHealthConnect() =>
      bridge.installOrUpdateHealthConnect();

  Future<bool> syncIfDue() async {
    if (!await store.isEnabled(userId)) return false;
    if (await bridge.checkAvailability() !=
            HealthConnectAvailability.available ||
        !await bridge.hasStepsReadPermission()) {
      return false;
    }

    final DateTime now = clock();
    final DateTime? previousAttempt = await store.lastSyncAttempt(userId);
    if (previousAttempt != null &&
        now.toUtc().difference(previousAttempt) < minimumSyncInterval) {
      return false;
    }
    await store.setLastSyncAttempt(userId, now);

    final DateTime start = DateTime(now.year, now.month, now.day);
    final int total = await bridge.readStepsTotal(start, now);
    if (total < 0 || total > 100_000) {
      throw const FormatException(
        'The daily step total is outside the allowed range.',
      );
    }
    await api.replaceImportedSteps(
      day: _formatDay(now),
      steps: total,
      timezoneOffsetMinutes: now.timeZoneOffset.inMinutes,
    );
    return true;
  }

  Future<void> disconnect() async {
    await store.setEnabled(userId, false);
    await bridge.revokePermissions();
  }

  Future<int> deleteImportedSteps() => api.deleteImportedSteps();

  String _formatDay(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-'
      '${value.month.toString().padLeft(2, '0')}-'
      '${value.day.toString().padLeft(2, '0')}';
}

class HealthPackageBridge implements HealthConnectBridge {
  HealthPackageBridge({Health? health, bool Function()? isAndroid})
    : _health = health ?? Health(),
      _isAndroid = isAndroid ?? (() => Platform.isAndroid);

  final Health _health;
  final bool Function() _isAndroid;

  @override
  Future<HealthConnectAvailability> checkAvailability() async {
    if (!_isAndroid()) return HealthConnectAvailability.unsupported;
    final HealthConnectSdkStatus? status = await _health
        .getHealthConnectSdkStatus();
    return switch (status) {
      HealthConnectSdkStatus.sdkAvailable =>
        HealthConnectAvailability.available,
      HealthConnectSdkStatus.sdkUnavailableProviderUpdateRequired =>
        HealthConnectAvailability.installRequired,
      HealthConnectSdkStatus.sdkUnavailable ||
      null => HealthConnectAvailability.unavailable,
    };
  }

  @override
  Future<bool> hasStepsReadPermission() async {
    if (!_isAndroid()) return false;
    return await _health.hasPermissions(
          <HealthDataType>[HealthDataType.STEPS],
          permissions: <HealthDataAccess>[HealthDataAccess.READ],
        ) ==
        true;
  }

  @override
  Future<bool> requestStepsReadPermission() async {
    if (!_isAndroid()) return false;
    const MethodChannel channel = MethodChannel(
      'com.tahasync.medaix/health_permissions',
    );
    final bool activityRecognitionGranted =
        await channel.invokeMethod<bool>(
          'requestActivityRecognitionPermission',
        ) ??
        false;
    if (!activityRecognitionGranted) return false;
    final bool requested = await _health.requestAuthorization(
      <HealthDataType>[HealthDataType.STEPS],
      permissions: <HealthDataAccess>[HealthDataAccess.READ],
    );
    return requested && await hasStepsReadPermission();
  }

  @override
  Future<int> readStepsTotal(DateTime start, DateTime end) =>
      _health.getTotalStepsInInterval(start, end);

  @override
  Future<void> revokePermissions() {
    if (!_isAndroid()) return Future<void>.value();
    return _health.revokePermissions();
  }

  @override
  Future<void> installOrUpdateHealthConnect() {
    if (!_isAndroid()) return Future<void>.value();
    return _health.installHealthConnect();
  }
}

class ApiImportedStepsApi implements ImportedStepsApi {
  const ApiImportedStepsApi(this._client);

  final ApiClient _client;

  @override
  Future<void> replaceImportedSteps({
    required String day,
    required int steps,
    required int timezoneOffsetMinutes,
  }) async {
    await _client.replaceImportedSteps(
      day: day,
      steps: steps,
      timezoneOffsetMinutes: timezoneOffsetMinutes,
    );
  }

  @override
  Future<int> deleteImportedSteps() async =>
      (await _client.deleteImportedSteps())['count'] as int? ?? 0;
}
