import 'package:flutter_test/flutter_test.dart';
import 'package:tahasync_medaix/features/wellness/data/fasting_store.dart';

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

void main() {
  test(
    'fasting day flags are user scoped, day scoped, and clearable',
    () async {
      final _MemoryFastingStorage storage = _MemoryFastingStorage();
      final FastingStore first = FastingStore('user-a', storage: storage);
      final FastingStore second = FastingStore('user-b', storage: storage);
      await first.savePreferences(
        enabled: true,
        startMinutes: 300,
        endMinutes: 1200,
      );
      await first.setFasting('2026-11-30', true);

      expect(await first.isFasting('2026-11-30'), isTrue);
      expect(await first.isFasting('2026-12-01'), isFalse);
      expect(await second.isFasting('2026-11-30'), isFalse);
      await first.clear();
      expect((await first.readPreferences()).enabled, isFalse);
      expect(await first.isFasting('2026-11-30'), isFalse);
    },
  );

  test('fasting buckets have stable exact start and end boundaries', () {
    expect(
      fastingBucketAt(minuteOfDay: 299, startMinute: 300, endMinute: 1200),
      FastingBucket.beforeDawn,
    );
    expect(
      fastingBucketAt(minuteOfDay: 300, startMinute: 300, endMinute: 1200),
      FastingBucket.duringFast,
    );
    expect(
      fastingBucketAt(minuteOfDay: 1199, startMinute: 300, endMinute: 1200),
      FastingBucket.duringFast,
    );
    expect(
      fastingBucketAt(minuteOfDay: 1200, startMinute: 300, endMinute: 1200),
      FastingBucket.afterSunset,
    );
  });

  test('stores water buckets locally and omits zero categories', () async {
    final _MemoryFastingStorage storage = _MemoryFastingStorage();
    final FastingStore store = FastingStore('user-a', storage: storage);
    await store.savePreferences(
      enabled: true,
      startMinutes: 300,
      endMinutes: 1200,
    );
    await store.setFasting('2026-11-30', true);
    await store.recordWater('2026-11-30', 250, 299);
    await store.recordWater('2026-11-30', 500, 300);

    final Map<FastingBucket, int> buckets = await store.readWaterBuckets(
      '2026-11-30',
    );
    expect(buckets, <FastingBucket, int>{
      FastingBucket.beforeDawn: 250,
      FastingBucket.duringFast: 500,
    });
    await store.removeWater('2026-11-30', FastingBucket.beforeDawn, 250);
    expect(await store.readWaterBuckets('2026-11-30'), <FastingBucket, int>{
      FastingBucket.duringFast: 500,
    });
  });
}
