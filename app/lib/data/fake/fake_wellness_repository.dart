/// Fake repository implementation isolated by feature responsibility.
library;

import '../../features/wellness/data/fasting_store.dart';
import '../../features/wellness/data/wellness_repository.dart';

/// Synthetic in-memory implementation for tests and local demos.
class FakeWellnessRepository implements WellnessRepository {
  FakeWellnessRepository({
    this.latency = const Duration(milliseconds: 200),
    this.userId = 'signed-out',
    this.clearFasting,
    this.fastingStore,
    WellnessDay? seed,
    DateTime Function()? clock,
  }) : _day =
           seed ??
           const WellnessDay(
             waterMl: 750,
             waterGoalMl: 2400,
             steps: 4120,
             stepGoal: 6000,
             exerciseLabel: null,
             stepGoalNote: 'goal set for your condition',
           ),
       _clock = clock ?? DateTime.now;

  final Duration latency;
  final String userId;
  final Future<void> Function()? clearFasting;
  final FastingStore? fastingStore;
  final DateTime Function() _clock;
  WellnessDay _day;
  final List<WellnessDay> _undoHistory = <WellnessDay>[];
  final List<(String, FastingBucket, int)?> _undoWaterBuckets =
      <(String, FastingBucket, int)?>[];

  @override
  Future<WellnessDay> today() async {
    await Future<void>.delayed(latency);
    return _day;
  }

  @override
  Future<List<WellnessDay>> week({DateTime? end}) async {
    await Future<void>.delayed(latency);
    final DateTime last = _calendarDay(end ?? _clock());
    final String today = _day.date ?? _formatDay(_calendarDay(_clock()));
    return <WellnessDay>[
      for (int index = 0; index < 7; index++)
        _weekDay(_formatDay(last.subtract(Duration(days: 6 - index))), today),
    ];
  }

  @override
  Future<WellnessDay> addWater(int ml) async {
    await Future<void>.delayed(latency);
    _undoHistory.add(_day);
    String? day = _day.date;
    day ??= _formatDay(_calendarDay(_clock()));
    final DateTime now = _clock();
    final FastingBucket? bucket = await fastingStore?.recordWater(
      day,
      ml,
      now.hour * 60 + now.minute,
    );
    _undoWaterBuckets.add(bucket == null ? null : (day, bucket, ml));
    final int next = _day.waterMl + ml;
    _day = _day.copyWith(waterMl: next);
    return _day;
  }

  @override
  Future<WellnessDay> addSteps(int steps) async {
    await Future<void>.delayed(latency);
    _undoHistory.add(_day);
    _undoWaterBuckets.add(null);
    _day = _day.copyWith(steps: _day.steps + steps);
    return _day;
  }

  @override
  Future<WellnessDay> logExercise(String label, {int minutes = 10}) async {
    await Future<void>.delayed(latency);
    _undoHistory.add(_day);
    _undoWaterBuckets.add(null);
    _day = _day.copyWith(
      exerciseLabel: label,
      exerciseMinutes: _day.exerciseMinutes + minutes,
    );
    return _day;
  }

  @override
  Future<WellnessDay> saveCheckIn(int score, {String? note}) async {
    await Future<void>.delayed(latency);
    _undoHistory.add(_day);
    _undoWaterBuckets.add(null);
    _day = _day.copyWith(
      checkIn: WellnessCheckIn(score: score, note: note),
    );
    return _day;
  }

  @override
  Future<WellnessDay> saveSleep(int minutes) async {
    await Future<void>.delayed(latency);
    _undoHistory.add(_day);
    _undoWaterBuckets.add(null);
    _day = _day.copyWith(sleepMinutes: minutes);
    return _day;
  }

  @override
  Future<WellnessDay?> undoLastEntry() async {
    await Future<void>.delayed(latency);
    if (_undoHistory.isEmpty) return null;
    _day = _undoHistory.removeLast();
    final (String, FastingBucket, int)? bucket = _undoWaterBuckets.removeLast();
    if (bucket != null) {
      await fastingStore?.removeWater(bucket.$1, bucket.$2, bucket.$3);
    }
    return _day;
  }

  @override
  Future<void> clearLocal() async {
    await clearFasting?.call();
    _undoHistory.clear();
    _undoWaterBuckets.clear();
    _day = const WellnessDay(
      waterMl: 0,
      waterGoalMl: 2400,
      steps: 0,
      stepGoal: 6000,
      exerciseLabel: null,
      stepGoalNote: 'general starting goal',
    );
  }

  WellnessDay _weekDay(String date, String today) => date == today
      ? _day.copyWith(date: date)
      : WellnessDay(
          waterMl: 0,
          waterGoalMl: _day.waterGoalMl,
          steps: 0,
          stepGoal: _day.stepGoal,
          exerciseLabel: null,
          stepGoalNote: _day.stepGoalNote,
          waterGoalNote: _day.waterGoalNote,
          date: date,
        );

  DateTime _calendarDay(DateTime value) =>
      DateTime.utc(value.year, value.month, value.day);

  String _formatDay(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-'
      '${value.month.toString().padLeft(2, '0')}-'
      '${value.day.toString().padLeft(2, '0')}';
}
