/// Personal daily wellness log for water, steps and recorded movement.
library;

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/widgets.dart';
import '../../../theme/app_theme.dart';
import '../../auth/data/session_errors.dart';
import '../../auth/providers/auth_providers.dart';
import '../../settings/providers/settings_providers.dart';
import '../../home/providers/home_providers.dart';
import '../data/fasting_store.dart';
import '../data/wellness_constants.dart';
import '../data/wellness_goal_celebration_store.dart';
import '../data/wellness_repository.dart';
import '../data/wellness_widget_service.dart';
import '../providers/health_connect_providers.dart';
import '../providers/wellness_providers.dart';
import 'wellness_content.dart';
import 'wellness_log_sheets.dart';

export '../data/wellness_constants.dart' show kWaterStepMl, formatThousands;

class WellnessScreen extends ConsumerStatefulWidget {
  const WellnessScreen({super.key});

  @override
  ConsumerState<WellnessScreen> createState() => _WellnessScreenState();
}

class _WellnessScreenState extends ConsumerState<WellnessScreen>
    with WidgetsBindingObserver {
  final Set<String> _scheduledCelebrations = <String>{};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_refresh());
  }

  Future<void> _addWater(int millilitres) async {
    final bool? ok = await ref
        .read(wellnessProvider.notifier)
        .addWater(millilitres);
    if (ok == null || !mounted) return;
    _finishMutation(
      ok,
      success: 'Added $millilitres ml of water',
      failure: 'Couldn’t log water. Today’s log is unchanged.',
    );
  }

  Future<void> _logSteps(int steps) async {
    final bool? ok = await ref.read(wellnessProvider.notifier).addSteps(steps);
    if (ok == null || !mounted) return;
    _finishMutation(
      ok,
      success: 'Added ${formatThousands(steps)} steps',
      failure: 'Couldn’t log steps. Today’s log is unchanged.',
    );
  }

  Future<void> _logActivity(String activity, int minutes) async {
    final bool? ok = await ref
        .read(wellnessProvider.notifier)
        .logExercise(activity, minutes: minutes);
    if (ok == null || !mounted) return;
    _finishMutation(
      ok,
      success: '$activity logged',
      failure: 'Couldn’t log the activity. Today’s log is unchanged.',
    );
  }

  void _finishMutation(
    bool ok, {
    required String success,
    required String failure,
  }) {
    playHaptic(context, (haptics) => ok ? haptics.success() : haptics.error());
    ref.invalidate(habitTodayProvider);
    ref.invalidate(wellnessWeekProvider);
    ref.invalidate(fastingWaterBucketsProvider);
    showToast(
      context,
      ok ? success : failure,
      duration: ok ? const Duration(seconds: 5) : AppMotion.toast,
      action: ok
          ? SnackBarAction(
              label: 'Undo',
              onPressed: () => unawaited(_undoLastEntry()),
            )
          : null,
    );
  }

  Future<void> _undoLastEntry() async {
    final WellnessDay? updated = await ref
        .read(wellnessProvider.notifier)
        .undoLastEntry();
    if (updated == null || !mounted) return;
    playHaptic(context, (haptics) => haptics.select());
    ref.invalidate(habitTodayProvider);
    ref.invalidate(wellnessWeekProvider);
    ref.invalidate(fastingWaterBucketsProvider);
  }

  Future<void> _openWaterSheet() async {
    final int? amount = await showWaterSheet(context);
    if (amount != null && mounted) await _addWater(amount);
  }

  Future<void> _openStepsSheet() async {
    final int? amount = await showStepsSheet(context);
    if (amount != null && mounted) await _logSteps(amount);
  }

  Future<void> _openMovementSheet() async {
    final MovementEntry? entry = await showMovementSheet(context);
    if (entry != null && mounted) {
      await _logActivity(entry.activity, entry.minutes);
    }
  }

  Future<void> _saveCheckIn(int score, String? note) async {
    final bool? ok = await ref
        .read(wellnessProvider.notifier)
        .saveCheckIn(score, note: note);
    if (ok == null || !mounted) return;
    if (ok) playHaptic(context, (haptics) => haptics.select());
    ref.invalidate(habitTodayProvider);
    ref.invalidate(wellnessWeekProvider);
    showToast(context, ok ? 'Check-in saved' : 'Couldn’t save the check-in.');
  }

  Future<void> _saveSleep(int minutes) async {
    final bool? ok = await ref
        .read(wellnessProvider.notifier)
        .saveSleep(minutes);
    if (ok == null || !mounted) return;
    ref.invalidate(habitTodayProvider);
    ref.invalidate(wellnessWeekProvider);
    showToast(context, ok ? 'Sleep saved' : 'Couldn’t save sleep.');
  }

  Future<void> _openSleepSheet() async {
    final int? minutes = await showSleepSheet(context);
    if (minutes != null && mounted) await _saveSleep(minutes);
  }

  Future<void> _setFastingDay(String userId, String day, bool enabled) async {
    final store = ref.read(fastingStoreProvider(userId));
    await store.setFasting(day, enabled);
    final preferences = await store.readPreferences();
    final reminders = await ref.read(remindersProvider.future);
    await ref
        .read(reminderSchedulerProvider)
        .sync(reminders, fasting: enabled ? preferences : null);
    ref.invalidate(fastingDayProvider((userId, day)));
    ref.invalidate(fastingTodayProvider((userId, day)));
    ref.invalidate(fastingWeekProvider);
    ref.invalidate(fastingWaterBucketsProvider);
    ref.invalidate(habitTodayProvider);
  }

  Future<void> _openDaySheet(WellnessDay day) =>
      showWellnessDaySheet(context, day);

  Future<void> _refresh() async {
    await ref.read(wellnessProvider.notifier).refresh();
    ref.invalidate(wellnessWeekProvider);
    try {
      await ref.read(wellnessWeekProvider.future);
    } on Exception {
      // The page state displays its own cached or error content.
    }
  }

  void _scheduleGoalCelebration(WellnessDay day) {
    final Set<String> reached = <String>{
      if (day.waterGoalMl != null &&
          day.waterGoalMl! > 0 &&
          day.waterMl >= day.waterGoalMl!)
        'water',
      if (day.stepGoal > 0 && day.steps >= day.stepGoal) 'steps',
      if (day.exerciseLabel != null) 'movement',
    };
    if (reached.isEmpty) return;

    final String userId =
        ref.read(authControllerProvider)?.userId ?? 'signed-out';
    final String date = day.date ?? _formatLocalDay(DateTime.now());
    final List<String> ordered = reached.toList()..sort();
    final String signature = '$userId:$date:${ordered.join(',')}';
    if (!_scheduledCelebrations.add(signature)) return;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_celebrateNewGoals(userId, date, reached));
    });
  }

  Future<void> _celebrateNewGoals(
    String userId,
    String date,
    Set<String> reached,
  ) async {
    try {
      final Set<String> newlyReached = await ref
          .read(wellnessGoalCelebrationStoreProvider)
          .markNewlyReached(userId: userId, day: date, reached: reached);
      if (!mounted) return;
      for (final String goal in newlyReached) {
        ref.read(appHapticsProvider).success();
        unawaited(ref.read(reminderSchedulerProvider).showGoalComplete(goal));
      }
    } on Object {
      // Celebration storage must never prevent the daily log from rendering.
    }
  }

  @override
  Widget build(BuildContext context) {
    final String? activeUserId = ref.watch(authControllerProvider)?.userId;
    final String? healthSourceLabel = activeUserId == null
        ? null
        : ref.watch(healthConnectSourceLabelProvider(activeUserId)).valueOrNull;
    ref.listen(wellnessProvider, (_, next) {
      final WellnessDay? day = next.valueOrNull;
      ref.read(appBannerProvider.notifier)
        ..setOutboxOffline(day?.isOffline == true)
        ..setOutboxSyncing((day?.pendingSyncCount ?? 0) > 0);
      if (day != null) {
        unawaited(
          WellnessWidgetService.refresh(day, sourceLabel: healthSourceLabel),
        );
      }
    });
    final AsyncValue<WellnessDay> day = ref.watch(wellnessProvider);
    final AsyncValue<List<WellnessDay>> week = ref.watch(wellnessWeekProvider);
    final String? userId = ref.watch(authControllerProvider)?.userId;
    final FastingPreferences? fastingPreferences = userId == null
        ? null
        : ref.watch(fastingPreferencesProvider(userId)).valueOrNull;
    final String todayKey = _formatLocalDay(DateTime.now());
    final bool fastingAvailable =
        fastingPreferences?.enabled == true &&
        fastingPreferences?.hasTimes == true;
    final bool fastingDay = userId != null && fastingAvailable
        ? ref.watch(fastingDayProvider((userId, todayKey))).valueOrNull ?? false
        : false;
    final Map<FastingBucket, int> fastingWaterBuckets =
        userId != null && fastingDay
        ? ref
                  .watch(fastingWaterBucketsProvider((userId, todayKey)))
                  .valueOrNull ??
              <FastingBucket, int>{}
        : <FastingBucket, int>{};
    final List<WellnessDay> weekValues =
        week.valueOrNull ?? const <WellnessDay>[];
    final Set<String> fastingDates = userId != null && weekValues.length == 7
        ? ref
                  .watch(
                    fastingWeekProvider((
                      userId,
                      weekValues.map((value) => value.date ?? '').join('|'),
                    )),
                  )
                  .valueOrNull ??
              <String>{}
        : <String>{};
    return AppScaffold(
      body: AppScreen(
        header: ScreenHeader(
          title: 'Wellness',
          subtitle: day.valueOrNull == null
              ? null
              : _dayLabel(day.valueOrNull!.date),
        ),
        onRefresh: _refresh,
        children: day.when(
          skipLoadingOnReload: true,
          skipLoadingOnRefresh: true,
          loading: _skeleton,
          error: (error, _) => [
            isSessionExpired(error)
                ? ErrorState.sessionExpired(
                    onPrimary: () => ref
                        .read(authControllerProvider.notifier)
                        .expireSession(),
                  )
                : ErrorCard(
                    title: 'Couldn’t load today’s habits',
                    message: friendlyWellnessError(
                      error,
                      'We couldn’t reach your habit log.',
                    ),
                    dataSafety: 'Unsynced entries stay saved on this device.',
                    onPrimary: () =>
                        ref.read(wellnessProvider.notifier).refresh(),
                  ),
          ],
          data: (value) {
            if (!fastingDay) _scheduleGoalCelebration(value);
            return wellnessContent(
              context,
              value,
              weekDays: week.valueOrNull ?? const <WellnessDay>[],
              weekLoading: week.isLoading,
              onOpenDay: _openDaySheet,
              onAddWater: _addWater,
              onLogSteps: _logSteps,
              onLogActivity: _logActivity,
              onOpenWater: _openWaterSheet,
              onOpenSteps: _openStepsSheet,
              onOpenMovement: _openMovementSheet,
              onSaveCheckIn: _saveCheckIn,
              onSaveSleep: _saveSleep,
              onOpenSleep: _openSleepSheet,
              fastingDay: fastingDay,
              fastingAvailable: fastingAvailable,
              fastingDates: fastingDates,
              fastingWaterBuckets: fastingWaterBuckets,
              healthSourceLabel: healthSourceLabel,
              onFastingChanged: userId == null
                  ? null
                  : (value) => _setFastingDay(userId, todayKey, value),
            );
          },
        ),
      ),
    );
  }

  List<Widget> _skeleton() => [
    const SkeletonCard(height: AppSize.habitRing + AppSpace.huge),
    const SizedBox(height: AppSpace.cardGap),
    BentoGrid(
      children: [
        for (int index = 0; index < 4; index++)
          const BentoTile(child: SkeletonCard(height: AppSize.tile)),
      ],
    ),
  ];
}

String _dayLabel(String? value) {
  if (value == null) return 'Your daily log';
  final DateTime? date = DateTime.tryParse(value);
  if (date == null) return 'Your daily log';
  const List<String> weekdays = <String>[
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];
  const List<String> months = <String>[
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];
  return '${weekdays[date.weekday - 1]}, ${months[date.month - 1]} ${date.day}';
}

String _formatLocalDay(DateTime value) =>
    '${value.year.toString().padLeft(4, '0')}-'
    '${value.month.toString().padLeft(2, '0')}-'
    '${value.day.toString().padLeft(2, '0')}';
