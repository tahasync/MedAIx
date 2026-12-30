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

class HealthInterval {
  const HealthInterval(
    this.start,
    this.end, {
    this.sourceName = '',
    this.sourceId = '',
    this.deviceModel,
  });

  final DateTime start;
  final DateTime end;
  final String sourceName;
  final String sourceId;
  final String? deviceModel;
}

class ImportedWorkout {
  const ImportedWorkout({
    required this.id,
    required this.start,
    required this.end,
    required this.label,
    this.sourceName = '',
    this.sourceId = '',
    this.deviceModel,
  });

  final String id;
  final DateTime start;
  final DateTime end;
  final String label;
  final String sourceName;
  final String sourceId;
  final String? deviceModel;

  int get minutes => end.difference(start).inMinutes.clamp(1, 480);
}

abstract interface class HealthConnectBridge {
  Future<HealthConnectAvailability> checkAvailability();
  Future<bool> hasStepsReadPermission();
  Future<bool> requestStepsReadPermission();
  Future<int> readStepsTotal(DateTime start, DateTime end);
  Future<void> revokePermissions();
  Future<void> installOrUpdateHealthConnect();

  Future<bool> hasSleepReadPermission() async => false;
  Future<bool> hasWorkoutReadPermission() async => false;
  Future<bool> requestReadPermissions() => requestStepsReadPermission();
  Future<List<HealthInterval>> readSleepSessions(
    DateTime start,
    DateTime end,
  ) async => <HealthInterval>[];
  Future<List<ImportedWorkout>> readWorkouts(
    DateTime start,
    DateTime end,
  ) async => <ImportedWorkout>[];
  Future<bool> hasBackgroundReadPermission() async => false;
  Future<bool> requestBackgroundReadPermission() async => false;
}

abstract interface class ImportedStepsApi {
  Future<void> replaceImportedSteps({
    required String day,
    required int steps,
    required int timezoneOffsetMinutes,
  });
  Future<void> replaceImportedSleep({
    required String day,
    required int minutes,
    required String? source,
    required int timezoneOffsetMinutes,
  }) async {}
  Future<void> logImportedWorkout({
    required String clientId,
    required String label,
    required int minutes,
    required DateTime occurredAt,
    required int timezoneOffsetMinutes,
  }) async {}
  Future<int> deleteImportedSteps();
}

abstract interface class HealthConnectLocalStore {
  Future<bool> isEnabled(String userId);
  Future<void> setEnabled(String userId, bool value);
  Future<DateTime?> lastSyncAttempt(String userId);
  Future<void> setLastSyncAttempt(String userId, DateTime value);
  Future<String?> sourceLabel(String userId) async => null;
  Future<void> setSourceLabel(String userId, String? value) async {}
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
  @override
  Future<String?> sourceLabel(String userId) =>
      _preferences.getString('${_prefix(userId)}source-label');
  @override
  Future<void> setSourceLabel(String userId, String? value) async {
    final String key = '${_prefix(userId)}source-label';
    if (value == null || value.isEmpty) {
      await _preferences.remove(key);
    } else {
      await _preferences.setString(key, value);
    }
  }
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
    final bool requested = await bridge.requestReadPermissions();
    if (!requested || !await bridge.hasStepsReadPermission()) {
      await store.setEnabled(userId, false);
      return HealthConnectStatus.permissionDenied;
    }
    await store.setEnabled(userId, true);
    await syncIfDue();
    return HealthConnectStatus.connected;
  }

  Future<void> installOrUpdateHealthConnect() =>
      bridge.installOrUpdateHealthConnect();

  Future<bool> syncIfDue({bool force = false}) async {
    if (!await store.isEnabled(userId) ||
        await bridge.checkAvailability() !=
            HealthConnectAvailability.available) {
      return false;
    }
    final bool stepsAllowed = await bridge.hasStepsReadPermission();
    final bool sleepAllowed = await bridge.hasSleepReadPermission();
    final bool workoutsAllowed = await bridge.hasWorkoutReadPermission();
    if (!stepsAllowed && !sleepAllowed && !workoutsAllowed) return false;
    final DateTime now = clock();
    final DateTime? previousAttempt = await store.lastSyncAttempt(userId);
    if (!force &&
        previousAttempt != null &&
        now.toUtc().difference(previousAttempt) < minimumSyncInterval) {
      return false;
    }
    await store.setLastSyncAttempt(userId, now);
    final int offset = now.timeZoneOffset.inMinutes;
    final String day = _formatDay(now);
    final List<String> sources = <String>[];
    if (stepsAllowed) {
      final int total = await bridge.readStepsTotal(
        DateTime(now.year, now.month, now.day),
        now,
      );
      if (total < 0 || total > 100000) {
        throw const FormatException(
          'The daily step total is outside the allowed range.',
        );
      }
      await api.replaceImportedSteps(
        day: day,
        steps: total,
        timezoneOffsetMinutes: offset,
      );
    }
    if (sleepAllowed) {
      try {
        final DateTime start = DateTime(now.year, now.month, now.day - 1, 18);
        final DateTime end = DateTime(now.year, now.month, now.day, 18);
        final List<HealthInterval> intervals = await bridge.readSleepSessions(
          start,
          end,
        );
        final int minutes = mergeSleepIntervals(intervals, start, end);
        for (final HealthInterval interval in intervals) {
          final String? source = detectWearableSource(
            interval.sourceName,
            interval.sourceId,
            interval.deviceModel,
          );
          if (source != null) sources.add(source);
        }
        await api.replaceImportedSleep(
          day: day,
          minutes: minutes,
          source: sources.firstOrNull,
          timezoneOffsetMinutes: offset,
        );
      } on Object {
        // A revoked/unsupported optional sleep permission must not block steps or workouts.
      }
    }
    if (workoutsAllowed) {
      try {
        final DateTime start = DateTime(now.year, now.month, now.day);
        final DateTime end = start
            .add(const Duration(days: 1))
            .subtract(const Duration(milliseconds: 1));
        final List<ImportedWorkout> workouts = await bridge.readWorkouts(
          start,
          end,
        );
        for (final ImportedWorkout workout in workouts) {
          final String? source = detectWearableSource(
            workout.sourceName,
            workout.sourceId,
            workout.deviceModel,
          );
          if (source != null) sources.add(source);
          await api.logImportedWorkout(
            clientId: workout.id,
            label: workout.label,
            minutes: workout.minutes,
            occurredAt: workout.start,
            timezoneOffsetMinutes: offset,
          );
        }
      } on Object {
        // Workouts are queried independently from steps and sleep.
      }
    }
    await store.setSourceLabel(
      userId,
      sources.isEmpty ? 'Health Connect' : sources.first,
    );
    return true;
  }

  Future<bool> requestBackgroundReadPermission() =>
      bridge.requestBackgroundReadPermission();
  Future<bool> hasBackgroundReadPermission() =>
      bridge.hasBackgroundReadPermission();
  Future<void> disconnect() async {
    await store.setEnabled(userId, false);
    await bridge.revokePermissions();
  }

  Future<int> deleteImportedSteps() => api.deleteImportedSteps();

  static int mergeSleepIntervals(
    List<HealthInterval> intervals,
    DateTime start,
    DateTime end,
  ) {
    final List<(DateTime, DateTime)> clipped =
        intervals
            .map(
              (interval) => (
                interval.start.isBefore(start) ? start : interval.start,
                interval.end.isAfter(end) ? end : interval.end,
              ),
            )
            .where((interval) => interval.$2.isAfter(interval.$1))
            .toList()
          ..sort((a, b) => a.$1.compareTo(b.$1));
    if (clipped.isEmpty) return 0;
    DateTime currentStart = clipped.first.$1;
    DateTime currentEnd = clipped.first.$2;
    int total = 0;
    for (final interval in clipped.skip(1)) {
      if (!interval.$1.isAfter(currentEnd)) {
        if (interval.$2.isAfter(currentEnd)) currentEnd = interval.$2;
      } else {
        total += currentEnd.difference(currentStart).inMinutes;
        currentStart = interval.$1;
        currentEnd = interval.$2;
      }
    }
    return total + currentEnd.difference(currentStart).inMinutes;
  }

  static String? detectWearableSource(
    String sourceName,
    String sourceId, [
    String? deviceModel,
  ]) {
    final String source = '$sourceName $sourceId ${deviceModel ?? ''}'
        .toLowerCase();
    if (source.contains('samsung') || source.contains('galaxy')) {
      return 'Watch · Samsung Health';
    }
    if (source.contains('fitbit')) return 'Watch · Fitbit';
    if (source.contains('pixel watch') || source.contains('pixel_watch')) {
      return 'Watch · Pixel Watch';
    }
    if (source.contains('garmin')) return 'Watch · Garmin Connect';
    if (source.contains('wear os') || source.contains('wearos')) {
      return 'Watch · Wear OS';
    }
    if (source.contains('google fit') ||
        source.contains('googlefit') ||
        source.contains('com.google.android.apps.fitness')) {
      return 'Google Fit';
    }
    if (sourceName.isNotEmpty || sourceId.isNotEmpty) return 'Health Connect';
    return null;
  }

  static String _formatDay(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';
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

  Future<bool> _has(HealthDataType type) async =>
      _isAndroid() &&
      await _health.hasPermissions(
            <HealthDataType>[type],
            permissions: <HealthDataAccess>[HealthDataAccess.READ],
          ) ==
          true;
  @override
  Future<bool> hasStepsReadPermission() => _has(HealthDataType.STEPS);
  @override
  Future<bool> hasSleepReadPermission() => _has(HealthDataType.SLEEP_SESSION);
  @override
  Future<bool> hasWorkoutReadPermission() => _has(HealthDataType.WORKOUT);
  @override
  Future<bool> requestStepsReadPermission() => requestReadPermissions();
  @override
  Future<bool> requestReadPermissions() async {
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
    await _health.requestAuthorization(
      <HealthDataType>[
        HealthDataType.STEPS,
        HealthDataType.SLEEP_SESSION,
        HealthDataType.WORKOUT,
      ],
      permissions: <HealthDataAccess>[
        HealthDataAccess.READ,
        HealthDataAccess.READ,
        HealthDataAccess.READ,
      ],
    );
    return hasStepsReadPermission();
  }

  @override
  Future<int> readStepsTotal(DateTime start, DateTime end) =>
      _health.getTotalStepsInInterval(start, end);
  @override
  Future<List<HealthInterval>> readSleepSessions(
    DateTime start,
    DateTime end,
  ) async {
    if (!_isAndroid() || !await hasSleepReadPermission()) {
      return <HealthInterval>[];
    }
    final points = await _health.getHealthDataFromTypes(
      types: <HealthDataType>[HealthDataType.SLEEP_SESSION],
      startTime: start,
      endTime: end,
    );
    return points
        .map(
          (point) => HealthInterval(
            point.dateFrom,
            point.dateTo,
            sourceName: point.sourceName,
            sourceId: point.sourceId,
            deviceModel: point.deviceModel,
          ),
        )
        .toList();
  }

  @override
  Future<List<ImportedWorkout>> readWorkouts(
    DateTime start,
    DateTime end,
  ) async {
    if (!_isAndroid() || !await hasWorkoutReadPermission()) {
      return <ImportedWorkout>[];
    }
    final points = await _health.getHealthDataFromTypes(
      types: <HealthDataType>[HealthDataType.WORKOUT],
      startTime: start,
      endTime: end,
    );
    return points.where((point) => point.value is WorkoutHealthValue).map((
      point,
    ) {
      final value = point.value as WorkoutHealthValue;
      return ImportedWorkout(
        id: workoutClientId(point.uuid, point.dateFrom),
        start: point.dateFrom,
        end: point.dateTo,
        label: mapWorkoutType(value.workoutActivityType.name),
        sourceName: point.sourceName,
        sourceId: point.sourceId,
        deviceModel: point.deviceModel,
      );
    }).toList();
  }

  static String mapWorkoutType(String type) {
    if (type == 'WALKING' || type == 'HIKING' || type == 'WALKING_TREADMILL') {
      return 'Walk';
    }
    if (type == 'RUNNING' || type == 'RUNNING_TREADMILL') return 'Run';
    if (type == 'BIKING' ||
        type == 'BIKING_STATIONARY' ||
        type == 'HAND_CYCLING') {
      return 'Cycling';
    }
    if (type.contains('STRENGTH') ||
        type == 'WEIGHTLIFTING' ||
        type == 'CALISTHENICS') {
      return 'Strength';
    }
    if (type == 'YOGA' ||
        type == 'PILATES' ||
        type == 'TAI_CHI' ||
        type == 'MIND_AND_BODY') {
      return 'Yoga';
    }
    return 'Workout';
  }

  static String workoutClientId(String uuid, DateTime start) {
    final String suffix = uuid.isNotEmpty
        ? uuid
        : '${start.millisecondsSinceEpoch ~/ 1000}';
    return 'hc-workout-$suffix';
  }

  @override
  Future<bool> hasBackgroundReadPermission() async =>
      _isAndroid() && await _health.isHealthDataInBackgroundAuthorized();
  @override
  Future<bool> requestBackgroundReadPermission() async =>
      _isAndroid() &&
      await _health.requestHealthDataInBackgroundAuthorization();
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
  Future<void> replaceImportedSleep({
    required String day,
    required int minutes,
    required String? source,
    required int timezoneOffsetMinutes,
  }) async {
    await _client.replaceImportedSleep(
      day: day,
      minutes: minutes,
      source: source,
      timezoneOffsetMinutes: timezoneOffsetMinutes,
    );
  }

  @override
  Future<void> logImportedWorkout({
    required String clientId,
    required String label,
    required int minutes,
    required DateTime occurredAt,
    required int timezoneOffsetMinutes,
  }) async {
    await _client.createWellnessLog(<String, Object?>{
      'client_id': clientId,
      'type': 'exercise',
      'value': minutes,
      'label': label,
      'occurred_at': occurredAt.toUtc().toIso8601String(),
      'timezone_offset_minutes': timezoneOffsetMinutes,
    });
  }

  @override
  Future<int> deleteImportedSteps() async =>
      (await _client.deleteImportedHealth())['count'] as int? ?? 0;
}
