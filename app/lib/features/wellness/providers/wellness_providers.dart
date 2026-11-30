/// Today's habits (water, steps, exercise) and the habit score.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/repositories.dart';
import '../../reports/data/reports_repository.dart';
import '../data/wellness_repository.dart';

/// Plain-language message for an error; never the raw exception.
String friendlyWellnessError(Object error, String fallback) =>
    error is RepositoryException ? error.message : fallback;

/// Today's log. Mutations keep the current data on screen (no flicker to
/// a skeleton) and return `true` on success, `false` on failure, or `null`
/// when ignored because another change is still in flight.
class WellnessController extends AsyncNotifier<WellnessDay> {
  bool _pending = false;

  @override
  Future<WellnessDay> build() => ref.watch(wellnessRepositoryProvider).today();

  Future<void> refresh() async {
    state = await AsyncValue.guard(
      () => ref.read(wellnessRepositoryProvider).today(),
    );
  }

  Future<bool?> addWater(int ml) => _mutate((repo) => repo.addWater(ml));

  Future<bool?> addSteps(int steps) => _mutate((repo) => repo.addSteps(steps));

  Future<bool?> logExercise(String label, {int minutes = 10}) =>
      _mutate((repo) => repo.logExercise(label, minutes: minutes));

  Future<bool?> saveCheckIn(int score, {String? note}) =>
      _mutate((repo) => repo.saveCheckIn(score, note: note));

  Future<bool?> saveSleep(int minutes) =>
      _mutate((repo) => repo.saveSleep(minutes));

  Future<WellnessDay?> undoLastEntry() async {
    if (_pending) return null;
    _pending = true;
    try {
      final WellnessDay? updated = await ref
          .read(wellnessRepositoryProvider)
          .undoLastEntry();
      if (updated != null) state = AsyncData(updated);
      return updated;
    } on Exception {
      return null;
    } finally {
      _pending = false;
    }
  }

  Future<bool?> _mutate(
    Future<WellnessDay> Function(WellnessRepository repo) action,
  ) async {
    if (_pending) return null;
    _pending = true;
    try {
      state = AsyncData(await action(ref.read(wellnessRepositoryProvider)));
      return true;
    } on Exception {
      return false;
    } finally {
      _pending = false;
    }
  }
}

final wellnessProvider = AsyncNotifierProvider<WellnessController, WellnessDay>(
  WellnessController.new,
);

final wellnessWeekProvider = FutureProvider<List<WellnessDay>>(
  (ref) => ref.watch(wellnessRepositoryProvider).week(),
);
