import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tahasync_medaix/data/api/api_client.dart';
import 'package:tahasync_medaix/features/wellness/data/api_wellness_repository.dart';
import 'package:tahasync_medaix/features/wellness/data/fasting_store.dart';
import 'package:tahasync_medaix/features/wellness/data/wellness_repository.dart';
import 'package:tahasync_medaix/features/wellness/data/wellness_widget_service.dart';

void main() {
  group('ApiWellnessRepository', () {
    late _MemoryWellnessStore store;
    late DateTime now;

    setUp(() {
      store = _MemoryWellnessStore();
      now = DateTime(2026, 10, 26, 10);
    });

    test('loads and caches the server day', () async {
      final ApiWellnessRepository repository = _repository(
        store: store,
        clock: () => now,
        handler: (request) async => _ok(_day(water: 500)),
      );

      final WellnessDay result = await repository.today();

      expect(result.waterMl, 500);
      expect(result.isOffline, isFalse);
      expect((await store.readDay('user-1', '2026-10-26'))?.waterMl, 500);
    });

    test('widget snapshot serializes the live wellness fields', () {
      final Map<String, Object> snapshot = wellnessWidgetSnapshot(
        WellnessDay(
          waterMl: 750,
          waterGoalMl: 2000,
          steps: 4200,
          stepGoal: 6000,
          exerciseLabel: 'Walk',
          exerciseMinutes: 20,
          sleepMinutes: 435,
          stepGoalNote: '',
        ),
        sourceLabel: 'Watch · Garmin Connect',
      );

      expect(snapshot, <String, Object>{
        'waterMl': 750,
        'waterGoalMl': 2000,
        'steps': 4200,
        'stepsGoal': 6000,
        'sleepMinutes': 435,
        'sleepGoalMinutes': 480,
        'exerciseMinutes': 20,
        'exerciseGoalMinutes': 30,
        'habitScore': 63,
        'lastSyncedLabel': 'Watch · Garmin Connect',
      });
    });

    test(
      'headless widget actions apply offline through the wellness outbox',
      () async {
        int requests = 0;
        final ApiWellnessRepository repository = ApiWellnessRepository(
          ApiClient(
            baseUrl: 'https://example.test',
            client: MockClient((_) async {
              requests++;
              return _unavailable();
            }),
          ),
          userId: 'user-1',
          localStore: store,
          deferNetwork: true,
          clock: () => now,
        );

        await applyWellnessWidgetAction('water250', repository);
        await applyWellnessWidgetAction('water500', repository);
        await applyWellnessWidgetAction('walk10', repository);
        final WellnessDay result = await repository.cachedToday();

        expect(requests, 0);
        expect(result.waterMl, 750);
        expect(result.exerciseLabel, 'Walk');
        expect(result.exerciseMinutes, 10);
        expect(result.pendingSyncCount, 3);
        expect(result.isOffline, isTrue);
      },
    );

    test('posts check-in privately and parses the returned day', () async {
      Map<String, dynamic>? submitted;
      final ApiWellnessRepository repository = _repository(
        store: store,
        clock: () => now,
        handler: (request) async {
          if (request.method == 'POST') {
            submitted = jsonDecode(request.body) as Map<String, dynamic>;
            return _ok(<String, Object?>{
              ..._day(),
              'checkin': <String, Object?>{'score': 1, 'note': 'Private note'},
            });
          }
          return _ok(_day());
        },
      );

      final WellnessDay saved = await repository.saveCheckIn(
        1,
        note: 'Private note',
      );

      expect(submitted?['type'], 'checkin');
      expect(submitted?['note'], 'Private note');
      expect(saved.checkIn?.score, 1);
      expect(saved.habitScore, 0);
    });

    test('reads old cached days without check-in or sleep fields', () async {
      await store.writeDay('user-1', '2026-10-26', _wellnessDay());
      final WellnessDay? cached = await store.readDay('user-1', '2026-10-26');
      expect(cached?.checkIn, isNull);
      expect(cached?.sleepMinutes, isNull);
    });

    test('keeps fasting buckets local and out of wellness requests', () async {
      final _MemoryFastingStorage storage = _MemoryFastingStorage();
      final FastingStore fasting = FastingStore('user-1', storage: storage);
      await fasting.savePreferences(
        enabled: true,
        startMinutes: 300,
        endMinutes: 1200,
      );
      await fasting.setFasting('2026-10-26', true);
      Map<String, dynamic>? submitted;
      final ApiWellnessRepository repository = ApiWellnessRepository(
        ApiClient(
          baseUrl: 'https://example.test',
          client: MockClient((request) async {
            submitted = jsonDecode(request.body) as Map<String, dynamic>;
            return _ok(_day(water: 250));
          }),
        ),
        userId: 'user-1',
        localStore: store,
        fastingStore: fasting,
        clock: () => now,
      );

      await repository.addWater(250);

      expect(submitted!.containsKey('fasting'), isFalse);
      expect(submitted!.containsKey('bucket'), isFalse);
      expect(await fasting.readWaterBuckets('2026-10-26'), <FastingBucket, int>{
        FastingBucket.duringFast: 250,
      });
    });

    test(
      'keeps an offline entry and replays it with the same client id',
      () async {
        bool online = false;
        final List<String> replayedIds = <String>[];
        final ApiWellnessRepository repository = _repository(
          store: store,
          clock: () => now,
          handler: (request) async {
            if (request.method == 'POST') {
              final Map<String, dynamic> entry =
                  jsonDecode(request.body) as Map<String, dynamic>;
              replayedIds.add(entry['client_id'] as String);
              if (!online) return _unavailable();
              return _ok(_day(water: 250));
            }
            if (!online) return _unavailable();
            return _ok(_day(water: 250));
          },
        );

        final WellnessDay offline = await repository.addWater(250);
        expect(offline.waterMl, 250);
        expect(offline.pendingSyncCount, 1);
        expect(offline.isOffline, isTrue);

        online = true;
        final WellnessDay synced = await repository.today();
        expect(synced.waterMl, 250);
        expect(synced.pendingSyncCount, 0);
        expect(synced.isOffline, isFalse);
        expect(replayedIds, hasLength(2));
        expect(replayedIds[0], replayedIds[1]);
      },
    );

    test(
      'does not convert authorization errors into offline entries',
      () async {
        final ApiWellnessRepository repository = _repository(
          store: store,
          clock: () => now,
          handler: (request) async => http.Response('{}', 401),
        );

        await expectLater(
          repository.addSteps(100),
          throwsA(isA<ApiException>()),
        );
        expect(await store.readPending('user-1'), isEmpty);
      },
    );

    test('clears only the selected account local data', () async {
      await store.writeDay('user-1', '2026-10-26', _wellnessDay(water: 500));
      await store.writeDay('user-2', '2026-10-26', _wellnessDay(water: 900));
      final ApiWellnessRepository repository = _repository(
        store: store,
        clock: () => now,
        handler: (request) async => _ok(_day()),
      );

      await repository.clearLocal();

      expect(await store.readDay('user-1', '2026-10-26'), isNull);
      expect((await store.readDay('user-2', '2026-10-26'))?.waterMl, 900);
    });

    test('loads and caches the seven server days oldest first', () async {
      final List<http.Request> requests = <http.Request>[];
      final ApiWellnessRepository repository = _repository(
        store: store,
        clock: () => now,
        handler: (request) async {
          requests.add(request);
          return _ok(_week());
        },
      );

      final List<WellnessDay> days = await repository.week();

      expect(days, hasLength(7));
      expect(days.first.date, '2026-10-20');
      expect(days.last.date, '2026-10-26');
      expect(requests.single.url.path, '/wellness/week');
      expect(requests.single.url.queryParameters['end'], '2026-10-26');
      expect((await store.readDay('user-1', '2026-10-20'))?.date, '2026-10-20');
    });

    test(
      'uses cached days and marks missing days empty while offline',
      () async {
        await store.writeDay('user-1', '2026-10-25', _wellnessDay(water: 500));
        final ApiWellnessRepository repository = _repository(
          store: store,
          clock: () => now,
          handler: (request) async => throw http.ClientException('offline'),
        );

        final List<WellnessDay> days = await repository.week();

        expect(days, hasLength(7));
        expect(days[5].date, '2026-10-25');
        expect(days[5].waterMl, 500);
        expect(days[5].isOffline, isTrue);
        expect(days[0].date, '2026-10-20');
        expect(days[0].waterMl, 0);
        expect(days[0].isOffline, isTrue);
      },
    );

    test('undo removes an unsynced entry from the outbox', () async {
      final List<String> methods = <String>[];
      final ApiWellnessRepository repository = _repository(
        store: store,
        clock: () => now,
        handler: (request) async {
          methods.add(request.method);
          return _unavailable();
        },
      );
      final WellnessDay logged = await repository.addWater(250);

      final WellnessDay? undone = await repository.undoLastEntry();

      expect(logged.waterMl, 250);
      expect(undone?.waterMl, 0);
      expect(await store.readPending('user-1'), isEmpty);
      expect(methods, <String>['POST']);
    });

    test('undo deletes a synced entry and caches the returned day', () async {
      final List<String> methods = <String>[];
      final ApiWellnessRepository repository = _repository(
        store: store,
        clock: () => now,
        handler: (request) async {
          methods.add(request.method);
          if (request.method == 'POST') return _ok(_day(water: 250));
          expect(request.url.path, matches(r'/wellness/log/user-1-.*'));
          expect(
            request.url.queryParameters['timezone_offset_minutes'],
            now.timeZoneOffset.inMinutes.toString(),
          );
          return _ok(_day(water: 0));
        },
      );
      await repository.addWater(250);

      final WellnessDay? undone = await repository.undoLastEntry();
      final WellnessDay? repeatedUndo = await repository.undoLastEntry();

      expect(undone?.waterMl, 0);
      expect(repeatedUndo, isNull);
      expect(methods, <String>['POST', 'DELETE']);
      expect((await store.readDay('user-1', '2026-10-26'))?.waterMl, 0);
    });

    test(
      'undo leaves a synced entry unchanged if the device is offline',
      () async {
        final ApiWellnessRepository repository = _repository(
          store: store,
          clock: () => now,
          handler: (request) async {
            if (request.method == 'POST') return _ok(_day(water: 250));
            throw http.ClientException('offline');
          },
        );
        await repository.addWater(250);

        final WellnessDay? undone = await repository.undoLastEntry();

        expect(undone, isNull);
        expect((await store.readDay('user-1', '2026-10-26'))?.waterMl, 250);
      },
    );
  });
}

ApiWellnessRepository _repository({
  required _MemoryWellnessStore store,
  required DateTime Function() clock,
  required Future<http.Response> Function(http.Request) handler,
}) => ApiWellnessRepository(
  ApiClient(baseUrl: 'https://example.test', client: MockClient(handler)),
  userId: 'user-1',
  localStore: store,
  clock: clock,
);

http.Response _ok(Map<String, Object?> body) => http.Response(
  jsonEncode(body),
  200,
  headers: {'content-type': 'application/json'},
);

http.Response _unavailable() => http.Response('{}', 503);

Map<String, Object?> _day({int water = 0}) => <String, Object?>{
  'date': '2026-10-26',
  'water_ml': water,
  'water_goal_ml': 2100,
  'water_goal_note': 'A starting estimate.',
  'steps': 0,
  'step_goal': 6000,
  'step_goal_note': 'A general starting goal.',
  'exercise_label': null,
  'exercise_minutes': 0,
  'daily_tip': 'Take small steps.',
};

Map<String, Object?> _week() => <String, Object?>{
  'days': <Map<String, Object?>>[
    for (int index = 0; index < 7; index++)
      <String, Object?>{
        ..._day(),
        'date': DateTime.utc(
          2026,
          10,
          20 + index,
        ).toIso8601String().substring(0, 10),
      },
  ],
};

WellnessDay _wellnessDay({int water = 0}) =>
    WellnessDay.fromJson(_day(water: water));

class _MemoryWellnessStore implements WellnessLocalStore {
  final Map<String, List<Map<String, dynamic>>> _pending = {};
  final Map<String, WellnessDay> _days = {};

  String _key(String userId, String day) => '$userId:$day';

  @override
  Future<void> clear(String userId) async {
    _pending.remove(userId);
    _days.removeWhere((key, value) => key.startsWith('$userId:'));
  }

  @override
  Future<WellnessDay?> readDay(String userId, String day) async =>
      _days[_key(userId, day)];

  @override
  Future<List<Map<String, dynamic>>> readPending(String userId) async =>
      List<Map<String, dynamic>>.of(_pending[userId] ?? const []);

  @override
  Future<void> writeDay(String userId, String day, WellnessDay value) async {
    _days[_key(userId, day)] = value;
  }

  @override
  Future<void> writePending(
    String userId,
    List<Map<String, dynamic>> entries,
  ) async {
    _pending[userId] = List<Map<String, dynamic>>.of(entries);
  }
}

class _MemoryFastingStorage implements FastingStorage {
  final Map<String, Object> values = <String, Object>{};

  @override
  Future<bool?> getBool(String key) async => values[key] as bool?;
  @override
  Future<int?> getInt(String key) async => values[key] as int?;
  @override
  Future<void> setBool(String key, bool value) async {
    values[key] = value;
  }

  @override
  Future<void> setInt(String key, int value) async {
    values[key] = value;
  }

  @override
  Future<void> remove(String key) async {
    values.remove(key);
  }

  @override
  Future<Set<String>> getKeys() async => values.keys.toSet();
}
