import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FastingPreferences {
  const FastingPreferences({
    this.enabled = false,
    this.startMinutes,
    this.endMinutes,
  });

  final bool enabled;
  final int? startMinutes;
  final int? endMinutes;
  bool get hasTimes => startMinutes != null && endMinutes != null;
}

abstract interface class FastingStorage {
  Future<bool?> getBool(String key);
  Future<int?> getInt(String key);
  Future<void> setBool(String key, bool value);
  Future<void> setInt(String key, int value);
  Future<void> remove(String key);
  Future<Set<String>> getKeys();
}

class SharedPreferencesFastingStorage implements FastingStorage {
  SharedPreferencesFastingStorage([SharedPreferencesAsync? preferences])
    : _preferences = preferences ?? SharedPreferencesAsync();

  final SharedPreferencesAsync _preferences;

  @override
  Future<bool?> getBool(String key) => _preferences.getBool(key);
  @override
  Future<int?> getInt(String key) => _preferences.getInt(key);
  @override
  Future<void> setBool(String key, bool value) =>
      _preferences.setBool(key, value);
  @override
  Future<void> setInt(String key, int value) => _preferences.setInt(key, value);
  @override
  Future<void> remove(String key) => _preferences.remove(key);
  @override
  Future<Set<String>> getKeys() => _preferences.getKeys();
}

class FastingStore {
  FastingStore(this.userId, {FastingStorage? storage})
    : _storage = storage ?? SharedPreferencesFastingStorage();

  final String userId;
  final FastingStorage _storage;
  String get _prefix => 'wellness.v1.$userId.fasting.';
  String get _enabledKey => '${_prefix}enabled';
  String get _startKey =>
      '$_prefix'
      'start';
  String get _endKey =>
      '$_prefix'
      'end';

  Future<FastingPreferences> readPreferences() async => FastingPreferences(
    enabled: await _storage.getBool(_enabledKey) ?? false,
    startMinutes: await _storage.getInt(_startKey),
    endMinutes: await _storage.getInt(_endKey),
  );

  Future<void> savePreferences({
    required bool enabled,
    int? startMinutes,
    int? endMinutes,
  }) async {
    await _storage.setBool(_enabledKey, enabled);
    if (startMinutes != null) await _storage.setInt(_startKey, startMinutes);
    if (endMinutes != null) await _storage.setInt(_endKey, endMinutes);
  }

  Future<bool> isFasting(String day) async =>
      await _storage.getBool('$_prefix$day') ?? false;

  Future<void> setFasting(String day, bool value) =>
      _storage.setBool('$_prefix$day', value);

  Future<FastingBucket?> recordWater(
    String day,
    int amount,
    int minuteOfDay,
  ) async {
    final FastingPreferences preferences = await readPreferences();
    if (!preferences.enabled ||
        !preferences.hasTimes ||
        !await isFasting(day)) {
      return null;
    }
    final FastingBucket bucket = fastingBucketAt(
      minuteOfDay: minuteOfDay,
      startMinute: preferences.startMinutes!,
      endMinute: preferences.endMinutes!,
    );
    final String key = _waterKey(day, bucket);
    await _storage.setInt(key, (await _storage.getInt(key) ?? 0) + amount);
    return bucket;
  }

  Future<void> removeWater(String day, FastingBucket bucket, int amount) async {
    final String key = _waterKey(day, bucket);
    final int current = await _storage.getInt(key) ?? 0;
    final int remaining = current - amount;
    if (remaining <= 0) {
      await _storage.remove(key);
    } else {
      await _storage.setInt(key, remaining);
    }
  }

  Future<Map<FastingBucket, int>> readWaterBuckets(String day) async {
    final Map<FastingBucket, int> result = <FastingBucket, int>{};
    for (final FastingBucket bucket in FastingBucket.values) {
      final int amount = await _storage.getInt(_waterKey(day, bucket)) ?? 0;
      if (amount > 0) result[bucket] = amount;
    }
    return result;
  }

  String _waterKey(String day, FastingBucket bucket) =>
      '${_prefix}water.$day.${bucket.name}';

  Future<void> clear() async {
    final Set<String> keys = await _storage.getKeys();
    for (final String key in keys.where((key) => key.startsWith(_prefix))) {
      await _storage.remove(key);
    }
  }
}

enum FastingBucket { beforeDawn, duringFast, afterSunset }

FastingBucket fastingBucketAt({
  required int minuteOfDay,
  required int startMinute,
  required int endMinute,
}) {
  if (startMinute < endMinute) {
    if (minuteOfDay < startMinute) return FastingBucket.beforeDawn;
    if (minuteOfDay < endMinute) return FastingBucket.duringFast;
    return FastingBucket.afterSunset;
  }
  if (minuteOfDay >= startMinute || minuteOfDay < endMinute) {
    return FastingBucket.duringFast;
  }
  return minuteOfDay < startMinute
      ? FastingBucket.beforeDawn
      : FastingBucket.afterSunset;
}

final fastingStoreProvider = Provider.family<FastingStore, String>(
  (ref, userId) => FastingStore(userId),
);

final fastingPreferencesProvider =
    FutureProvider.family<FastingPreferences, String>(
      (ref, userId) =>
          ref.watch(fastingStoreProvider(userId)).readPreferences(),
    );

final fastingDayProvider = FutureProvider.family<bool, (String, String)>(
  (ref, key) => ref.watch(fastingStoreProvider(key.$1)).isFasting(key.$2),
);

final fastingWaterBucketsProvider =
    FutureProvider.family<Map<FastingBucket, int>, (String, String)>((
      ref,
      key,
    ) {
      return ref.watch(fastingStoreProvider(key.$1)).readWaterBuckets(key.$2);
    });

final fastingTodayProvider = FutureProvider.family<bool, (String, String)>((
  ref,
  key,
) async {
  final String userId = key.$1;
  final Future<FastingPreferences> preferencesFuture = ref.watch(
    fastingPreferencesProvider(userId).future,
  );
  final FastingStore store = ref.watch(fastingStoreProvider(userId));
  final FastingPreferences preferences = await preferencesFuture;
  if (!preferences.enabled || !preferences.hasTimes) return false;
  return store.isFasting(key.$2);
});

final fastingWeekProvider =
    FutureProvider.family<Set<String>, (String, String)>((ref, key) async {
      final Future<FastingPreferences> preferencesFuture = ref.watch(
        fastingPreferencesProvider(key.$1).future,
      );
      final FastingStore store = ref.watch(fastingStoreProvider(key.$1));
      final FastingPreferences preferences = await preferencesFuture;
      if (!preferences.enabled || !preferences.hasTimes) return <String>{};
      final Set<String> days = <String>{};
      for (final String day
          in key.$2.split('|').where((value) => value.isNotEmpty)) {
        if (await store.isFasting(day)) days.add(day);
      }
      return days;
    });
