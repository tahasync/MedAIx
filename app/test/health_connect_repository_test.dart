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

  @override
  Future<HealthConnectAvailability> checkAvailability() async => availability;

  @override
  Future<bool> hasStepsReadPermission() async => permissionGranted;

  @override
  Future<bool> requestStepsReadPermission() async {
    requestedStepsRead++;
    permissionGranted = true;
    return permissionGranted;
  }

  @override
  Future<int> readStepsTotal(DateTime start, DateTime end) async {
    reads++;
    return steps;
  }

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

  @override
  Future<bool> isEnabled(String userId) async => enabled;

  @override
  Future<void> setEnabled(String userId, bool value) async => enabled = value;

  @override
  Future<DateTime?> lastSyncAttempt(String userId) async => lastAttempt;

  @override
  Future<void> setLastSyncAttempt(String userId, DateTime value) async =>
      lastAttempt = value;
}
