import 'package:flutter_test/flutter_test.dart';
import 'package:tahasync_medaix/features/wellness/data/health_connect_repository.dart';

void main() {
  test(
    'sync replaces one local day and skips attempts within five minutes',
    () async {
      DateTime now = DateTime(2026, 11, 30, 12);
      final _Bridge bridge = _Bridge()
        ..steps = 1200
        ..permissionGranted = true;
      final _Api api = _Api();
      final _Store store = _Store()..enabled = true;
      final HealthConnectRepository repository = HealthConnectRepository(
        userId: 'user-1',
        bridge: bridge,
        api: api,
        store: store,
        clock: () => now,
      );

      expect(await repository.syncIfDue(), isTrue);
      expect(api.days.single, '2026-11-30');
      expect(api.totals.single, 1200);
      now = now.add(const Duration(minutes: 4, seconds: 59));
      expect(await repository.syncIfDue(), isFalse);
      now = now.add(const Duration(seconds: 1));
      bridge.steps = 2400;
      expect(await repository.syncIfDue(), isTrue);
      expect(api.days, <String>['2026-11-30', '2026-11-30']);
      expect(api.totals, <int>[1200, 2400]);
      expect(bridge.reads, 2);
    },
  );

  test('merges overlapping sleep windows inside the requested range', () {
    final DateTime start = DateTime(2026, 11, 30, 18);
    final DateTime end = DateTime(2026, 12, 1, 18);
    final int minutes = HealthConnectRepository.mergeSleepIntervals(
      <HealthInterval>[
        HealthInterval(
          start.subtract(const Duration(hours: 1)),
          DateTime(2026, 12, 1, 1),
        ),
        HealthInterval(DateTime(2026, 11, 30, 23), DateTime(2026, 12, 1, 3)),
      ],
      start,
      end,
    );

    expect(minutes, 540);
  });

  test('maps watch workout types and creates stable Health Connect ids', () {
    expect(HealthPackageBridge.mapWorkoutType('WALKING'), 'Walk');
    expect(HealthPackageBridge.mapWorkoutType('RUNNING_TREADMILL'), 'Run');
    expect(HealthPackageBridge.mapWorkoutType('BIKING'), 'Cycling');
    expect(HealthPackageBridge.mapWorkoutType('STRENGTH_TRAINING'), 'Strength');
    expect(HealthPackageBridge.mapWorkoutType('YOGA'), 'Yoga');
    expect(HealthPackageBridge.mapWorkoutType('PICKLEBALL'), 'Workout');
    final DateTime start = DateTime(2026, 11, 30, 9);
    expect(
      HealthPackageBridge.workoutClientId('record-42', start),
      'hc-workout-record-42',
    );
    expect(
      HealthPackageBridge.workoutClientId('', start),
      'hc-workout-${start.millisecondsSinceEpoch ~/ 1000}',
    );
  });

  test('recognizes common wearable source labels', () {
    expect(
      HealthConnectRepository.detectWearableSource(
        'Samsung Health',
        'com.sec.android.app.shealth',
      ),
      'Watch · Samsung Health',
    );
    expect(
      HealthConnectRepository.detectWearableSource(
        'Fitbit',
        'com.fitbit.FitbitMobile',
      ),
      'Watch · Fitbit',
    );
    expect(
      HealthConnectRepository.detectWearableSource('', '', 'Pixel Watch 3'),
      'Watch · Pixel Watch',
    );
    expect(
      HealthConnectRepository.detectWearableSource('Garmin Connect', 'garmin'),
      'Watch · Garmin Connect',
    );
  });

  test('connect asks for steps read only and performs a due sync', () async {
    final _Bridge bridge = _Bridge()..steps = 800;
    final _Api api = _Api();
    final HealthConnectRepository repository = HealthConnectRepository(
      userId: 'user-1',
      bridge: bridge,
      api: api,
      store: _Store(),
      clock: () => DateTime(2026, 11, 30, 12),
    );

    expect(await repository.connect(), HealthConnectStatus.connected);
    expect(bridge.requestedStepsRead, 1);
    expect(bridge.requestedOtherDataTypes, isFalse);
    expect(api.totals, <int>[800]);
  });

  test('disconnect revokes access without deleting imported history', () async {
    final _Bridge bridge = _Bridge()..permissionGranted = true;
    final _Api api = _Api();
    final _Store store = _Store()..enabled = true;
    final HealthConnectRepository repository = HealthConnectRepository(
      userId: 'user-1',
      bridge: bridge,
      api: api,
      store: store,
    );

    await repository.disconnect();

    expect(store.enabled, isFalse);
    expect(bridge.revoked, 1);
    expect(api.deleteCalls, 0);
  });

  test(
    'sync imports merged sleep and a deterministic workout record',
    () async {
      final DateTime now = DateTime(2026, 11, 30, 12);
      final _Bridge bridge = _Bridge()
        ..permissionGranted = true
        ..sleepPermissionGranted = true
        ..workoutPermissionGranted = true
        ..sleepSessions = <HealthInterval>[
          HealthInterval(
            DateTime(2026, 11, 30, 0),
            DateTime(2026, 11, 30, 6),
            sourceName: 'Garmin Connect',
          ),
          HealthInterval(
            DateTime(2026, 11, 30, 5),
            DateTime(2026, 11, 30, 7),
            sourceName: 'Garmin Connect',
          ),
        ]
        ..workouts = <ImportedWorkout>[
          ImportedWorkout(
            id: 'hc-workout-watch-session-1',
            start: DateTime(2026, 11, 30, 9),
            end: DateTime(2026, 11, 30, 9, 34),
            label: 'Run',
            sourceName: 'Garmin Connect',
          ),
        ];
      final _Api api = _Api();
      final _Store store = _Store()..enabled = true;
      final HealthConnectRepository repository = HealthConnectRepository(
        userId: 'user-1',
        bridge: bridge,
        api: api,
        store: store,
        clock: () => now,
      );

      expect(await repository.syncIfDue(force: true), isTrue);

      expect(api.sleepMinutes, <int>[420]);
      expect(api.workoutIds, <String>['hc-workout-watch-session-1']);
      expect(api.workoutLabels, <String>['Run']);
      expect(await store.sourceLabel('user-1'), 'Watch · Garmin Connect');
    },
  );

  test('delete imported steps is separate from disconnect', () async {
    final _Bridge bridge = _Bridge()..permissionGranted = true;
    final _Api api = _Api();
    final HealthConnectRepository repository = HealthConnectRepository(
      userId: 'user-1',
      bridge: bridge,
      api: api,
      store: _Store()..enabled = true,
    );

    expect(await repository.deleteImportedSteps(), 3);

    expect(api.deleteCalls, 1);
    expect(bridge.revoked, 0);
  });

  test(
    'sync does nothing when disconnected or permission is missing',
    () async {
      final _Bridge bridge = _Bridge();
      final _Api api = _Api();
      final HealthConnectRepository repository = HealthConnectRepository(
        userId: 'user-1',
        bridge: bridge,
        api: api,
        store: _Store(),
      );

      expect(await repository.syncIfDue(), isFalse);
      expect(bridge.reads, 0);
      expect(api.totals, isEmpty);
    },
  );
}

class _Bridge implements HealthConnectBridge {
  HealthConnectAvailability availability = HealthConnectAvailability.available;
  bool permissionGranted = false;
  int steps = 0;
  int requestedStepsRead = 0;
  bool requestedOtherDataTypes = false;
  int reads = 0;
  int revoked = 0;
  bool sleepPermissionGranted = false;
  bool workoutPermissionGranted = false;
  List<HealthInterval> sleepSessions = <HealthInterval>[];
  List<ImportedWorkout> workouts = <ImportedWorkout>[];

  @override
  Future<HealthConnectAvailability> checkAvailability() async => availability;

  @override
  Future<bool> hasStepsReadPermission() async => permissionGranted;

  @override
  Future<bool> hasSleepReadPermission() async => sleepPermissionGranted;

  @override
  Future<bool> hasWorkoutReadPermission() async => workoutPermissionGranted;

  @override
  Future<bool> requestStepsReadPermission() async {
    requestedStepsRead++;
    permissionGranted = true;
    return permissionGranted;
  }

  @override
  Future<bool> requestReadPermissions() => requestStepsReadPermission();

  @override
  Future<bool> hasBackgroundReadPermission() async => false;

  @override
  Future<bool> requestBackgroundReadPermission() async => false;

  @override
  Future<int> readStepsTotal(DateTime start, DateTime end) async {
    reads++;
    return steps;
  }

  @override
  Future<List<HealthInterval>> readSleepSessions(
    DateTime start,
    DateTime end,
  ) async => sleepSessions;

  @override
  Future<List<ImportedWorkout>> readWorkouts(
    DateTime start,
    DateTime end,
  ) async => workouts;

  @override
  Future<void> revokePermissions() async {
    revoked++;
    permissionGranted = false;
  }

  @override
  Future<void> installOrUpdateHealthConnect() async {}
}

class _Api implements ImportedStepsApi {
  final List<String> days = <String>[];
  final List<int> totals = <int>[];
  int deleteCalls = 0;
  final List<int> sleepMinutes = <int>[];
  final List<String> workoutIds = <String>[];
  final List<String> workoutLabels = <String>[];

  @override
  Future<void> replaceImportedSleep({
    required String day,
    required int minutes,
    required String? source,
    required int timezoneOffsetMinutes,
  }) async {
    sleepMinutes.add(minutes);
  }

  @override
  Future<void> logImportedWorkout({
    required String clientId,
    required String label,
    required int minutes,
    required DateTime occurredAt,
    required int timezoneOffsetMinutes,
  }) async {
    workoutIds.add(clientId);
    workoutLabels.add(label);
  }

  @override
  Future<void> replaceImportedSteps({
    required String day,
    required int steps,
    required int timezoneOffsetMinutes,
  }) async {
    days.add(day);
    totals.add(steps);
  }

  @override
  Future<int> deleteImportedSteps() async {
    deleteCalls++;
    return 3;
  }
}

class _Store implements HealthConnectLocalStore {
  bool enabled = false;
  DateTime? lastAttempt;
  String? source;

  @override
  Future<bool> isEnabled(String userId) async => enabled;

  @override
  Future<void> setEnabled(String userId, bool value) async => enabled = value;

  @override
  Future<DateTime?> lastSyncAttempt(String userId) async => lastAttempt;

  @override
  Future<void> setLastSyncAttempt(String userId, DateTime value) async =>
      lastAttempt = value;

  @override
  Future<String?> sourceLabel(String userId) async => source;

  @override
  Future<void> setSourceLabel(String userId, String? value) async =>
      source = value;
}
