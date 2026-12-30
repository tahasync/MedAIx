/// Today's habits (water, steps, exercise) and the habit score.
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/repositories.dart';
import '../../auth/providers/auth_providers.dart';
import '../../reports/data/reports_repository.dart';
import '../data/health_connect_repository.dart';
import '../data/wellness_repository.dart';
import '../data/wellness_widget_service.dart';

/// Plain-language message for an error; never the raw exception.
String friendlyWellnessError(Object error, String fallback) =>
    error is RepositoryException ? error.message : fallback;

/// Today's log. Mutations keep the current data on screen (no flicker to
/// a skeleton) and return `true` on success, `false` on failure, or `null`
/// when ignored because another change is still in flight.
class WellnessController extends AsyncNotifier<WellnessDay> {
  bool _pending = false;

  @override
  Future<WellnessDay> build() async {
    final WellnessDay day = await ref.watch(wellnessRepositoryProvider).today();
    unawaited(_refreshWidget(day));
    unawaited(WellnessWidgetService.clearDirty());
    return day;
  }

  Future<void> refresh() async {
    state = await AsyncValue.guard(
      () => ref.read(wellnessRepositoryProvider).today(),
    );
    final WellnessDay? day = state.valueOrNull;
    if (day != null) {
      unawaited(_refreshWidget(day));
      unawaited(WellnessWidgetService.clearDirty());
    }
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
      if (updated != null) unawaited(_refreshWidget(updated));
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
      unawaited(_refreshWidget(state.requireValue));
      return true;
    } on Exception {
      return false;
    } finally {
      _pending = false;
    }
  }

  Future<void> _refreshWidget(WellnessDay day) async {
    if (kIsWeb || !Platform.isAndroid) return;
    final String? userId = ref.read(authControllerProvider)?.userId;
    if (userId == null) return;
    final String? source = await SharedPreferencesHealthConnectStore()
        .sourceLabel(userId);
    await WellnessWidgetService.refresh(
      day,
      userId: userId,
      sourceLabel: source,
    );
  }
}

final wellnessProvider = AsyncNotifierProvider<WellnessController, WellnessDay>(
  WellnessController.new,
);

final wellnessWeekProvider = FutureProvider<List<WellnessDay>>(
  (ref) => ref.watch(wellnessRepositoryProvider).week(),
);
