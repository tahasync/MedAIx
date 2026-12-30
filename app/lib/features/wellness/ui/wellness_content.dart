/// Habit cards displayed below the daily Wellness score.
library;

import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/widgets.dart';
import '../../../theme/app_theme.dart';
import '../data/fasting_store.dart';
import '../data/wellness_constants.dart';
import '../data/wellness_repository.dart';
import 'widgets/checkin_tile.dart';
import 'widgets/habit_tile.dart';
import 'widgets/quick_add_chips.dart';
import 'widgets/wellness_hero.dart';
import 'widgets/wellness_week_strip.dart';

List<Widget> wellnessContent(
  BuildContext context,
  WellnessDay day, {
  required List<WellnessDay> weekDays,
  required bool weekLoading,
  required ValueChanged<WellnessDay> onOpenDay,
  required Future<void> Function(int) onAddWater,
  required Future<void> Function(int) onLogSteps,
  required Future<void> Function(String, int) onLogActivity,
  required Future<void> Function() onOpenWater,
  required Future<void> Function() onOpenSteps,
  required Future<void> Function() onOpenMovement,
  required Future<void> Function(int, String?) onSaveCheckIn,
  required Future<void> Function(int) onSaveSleep,
  required Future<void> Function() onOpenSleep,
  required bool fastingDay,
  required bool fastingAvailable,
  required ValueChanged<bool>? onFastingChanged,
  required Set<String> fastingDates,
  required Map<FastingBucket, int> fastingWaterBuckets,
  String? healthSourceLabel,
  DateTime? healthSyncAttempt,
}) {
  final accents = context.accents;
  final bool waterRemaining =
      _isZeroDay(day) ||
      (day.waterGoalMl != null &&
          day.waterGoalMl! > 0 &&
          day.waterMl < day.waterGoalMl!);
  final String nextAction = _isZeroDay(day)
      ? 'Start with a glass of water.'
      : waterRemaining
      ? 'Log a glass of water'
      : day.exerciseLabel == null
      ? 'Take a 10 minute walk'
      : day.sleepMinutes == null
      ? 'Log last night’s sleep'
      : 'Review today’s habits';
  final VoidCallback? nextActionTap = fastingDay
      ? null
      : waterRemaining
      ? () => onAddWater(250)
      : day.exerciseLabel == null
      ? () => onLogActivity('Walk', 10)
      : day.sleepMinutes == null
      ? onOpenSleep
      : null;
  return [
    WellnessHero(
      day: day,
      isZero: _isZeroDay(day),
      fastingDay: fastingDay,
      nextAction: nextActionTap == null ? null : nextAction,
      onNextAction: nextActionTap,
      actionLabel: waterRemaining
          ? '+250 ml water'
          : day.exerciseLabel == null
          ? 'Log 10m walk'
          : day.sleepMinutes == null
          ? 'Log sleep'
          : null,
    ),
    const SizedBox(height: AppSpace.md),
    WellnessWeekStrip(
      days: weekDays,
      loading: weekLoading,
      onDaySelected: onOpenDay,
      fastingDates: fastingDates,
    ),
    if (fastingAvailable)
      AppCard(
        depth: ClayDepth.calm,
        child: ListRow(
          title: 'Fasting today',
          subtitle: 'Device only. Goals pause for this day.',
          trailing: AppSwitch(
            value: fastingDay,
            label: 'Fasting today',
            onChanged: onFastingChanged,
          ),
        ),
      ),
    const SectionTitle('Habits'),
    BentoGrid(
      children: [
        BentoTile(
          accent: accents.water,
          depth: ClayDepth.raised,
          padding: const EdgeInsets.all(AppSpace.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              HabitTile(
                accent: accents.water,
                icon: LucideIcons.droplet,
                title: 'Water',
                value: formatThousands(day.waterMl),
                detail: day.waterGoalMl == null
                    ? 'ml logged today'
                    : fastingDay
                    ? 'ml logged today'
                    : 'of ${formatThousands(day.waterGoalMl!)} ml',
                fluidLimit: day.waterGoalMl == null,
                progress:
                    fastingDay ||
                        day.waterGoalMl == null ||
                        day.waterGoalMl! <= 0
                    ? null
                    : day.waterProgress,
                progressLabel: _waterSemantics(day),
                goalReached:
                    !fastingDay &&
                    day.waterGoalMl != null &&
                    day.waterGoalMl! > 0 &&
                    day.waterProgress >= 1,
                pendingSync: day.pendingSyncCount > 0,
                actions: [
                  QuickAddOption(
                    label: '+$kWaterStepMl ml',
                    semanticsLabel: 'Add $kWaterStepMl millilitres of water',
                    onTap: () => onAddWater(kWaterStepMl),
                  ),
                  QuickAddOption(
                    label: '+500 ml',
                    semanticsLabel: 'Add 500 millilitres of water',
                    onTap: () => onAddWater(500),
                  ),
                  QuickAddOption(
                    label: 'Custom',
                    semanticsLabel: 'Add a custom amount of water',
                    onTap: onOpenWater,
                  ),
                ],
                equalActions: true,
              ),
              if (fastingDay && fastingWaterBuckets.isNotEmpty) ...[
                const SizedBox(height: AppSpace.sm),
                for (final FastingBucket bucket in FastingBucket.values)
                  if ((fastingWaterBuckets[bucket] ?? 0) > 0)
                    Padding(
                      padding: const EdgeInsets.only(bottom: AppSpace.xs),
                      child: Text(
                        '${_fastingBucketName(bucket)} · ${formatThousands(fastingWaterBuckets[bucket]!)} ml',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: context.colors.muted,
                        ),
                      ),
                    ),
              ],
            ],
          ),
        ),
        BentoTile(
          accent: accents.steps,
          depth: ClayDepth.raised,
          padding: const EdgeInsets.all(AppSpace.lg),
          child: HabitTile(
            accent: accents.steps,
            icon: LucideIcons.footprints,
            title: 'Steps',
            value: formatThousands(day.steps),
            detail: !fastingDay && day.stepGoal > 0
                ? 'of ${formatThousands(day.stepGoal)} steps'
                : 'steps logged today',
            progress: !fastingDay && day.stepGoal > 0 ? day.stepProgress : null,
            progressLabel: _stepsSemantics(day),
            goalReached:
                !fastingDay && day.stepGoal > 0 && day.stepProgress >= 1,
            pendingSync: day.pendingSyncCount > 0,
            sourceLabel: day.steps > 0 ? healthSourceLabel : null,
            syncAttempt: healthSyncAttempt,
            actions: [
              QuickAddOption(
                label: '+1,000 steps',
                semanticsLabel: 'Add 1,000 steps',
                onTap: () => onLogSteps(1000),
              ),
              QuickAddOption(
                label: '+500 steps',
                semanticsLabel: 'Add 500 steps',
                onTap: () => onLogSteps(500),
              ),
              QuickAddOption(
                label: 'Custom',
                semanticsLabel: 'Add a custom number of steps',
                onTap: onOpenSteps,
              ),
            ],
            equalActions: true,
          ),
        ),
        BentoTile(
          span: 2,
          accent: accents.movement,
          depth: ClayDepth.raised,
          padding: const EdgeInsets.all(AppSpace.lg),
          child: HabitTile(
            accent: accents.movement,
            icon: LucideIcons.heartPulse,
            title: 'Movement',
            value: day.exerciseLabel == null
                ? 'No activity logged today'
                : '${day.exerciseLabel} · ${day.exerciseMinutes} min today',
            detail: day.exerciseLabel == null ? '' : 'Activity logged today',
            goalReached: !fastingDay && day.exerciseLabel != null,
            pendingSync: day.pendingSyncCount > 0,
            syncAttempt: healthSyncAttempt,
            sourceLabel: day.exerciseLabel == null ? null : healthSourceLabel,
            equalActions: true,
            actions: [
              QuickAddOption(
                label: 'Walk · 10 min',
                semanticsLabel: 'Log a 10 minute walk',
                onTap: () => onLogActivity('Walk', 10),
              ),
              QuickAddOption(
                label: 'Stretch · 10 min',
                semanticsLabel: 'Log 10 minutes of stretching',
                onTap: () => onLogActivity('Stretch', 10),
              ),
              QuickAddOption(
                label: 'Other activity',
                semanticsLabel: 'Log another activity',
                onTap: onOpenMovement,
              ),
            ],
          ),
        ),
        BentoTile(
          span: 2,
          depth: ClayDepth.calm,
          child: CheckInTile(value: day.checkIn, onSave: onSaveCheckIn),
        ),
        BentoTile(
          depth: ClayDepth.calm,
          child: HabitTile(
            icon: LucideIcons.moon,
            title: 'Sleep',
            syncAttempt: healthSyncAttempt,
            sourceLabel: day.sleepMinutes == null ? null : healthSourceLabel,
            value: day.sleepMinutes == null
                ? 'No sleep logged'
                : formatSleep(day.sleepMinutes!),
            detail: day.sleepMinutes == null ? 'Log only' : 'Logged today',
            actions: [
              for (final int minutes in const <int>[360, 420, 480])
                QuickAddOption(
                  label: '${minutes ~/ 60} h',
                  semanticsLabel: 'Log ${minutes ~/ 60} hours of sleep',
                  onTap: () => onSaveSleep(minutes),
                ),
              QuickAddOption(
                label: 'Custom',
                semanticsLabel: 'Log custom sleep duration',
                onTap: onOpenSleep,
              ),
            ],
          ),
        ),
        if (!fastingDay)
          BentoTile(
            span: 2,
            depth: ClayDepth.calm,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const CardTag(
                  icon: LucideIcons.lightbulb,
                  label: 'A note for today',
                ),
                Text(
                  day.dailyTip,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ],
            ),
          ),
      ],
    ),
  ];
}

String formatSleep(int minutes) {
  if (minutes <= 0) return '0 min';
  final int hours = minutes ~/ 60;
  final int remainder = minutes % 60;
  if (hours == 0) return '$remainder min';
  if (remainder == 0) return '$hours h';
  return '$hours h $remainder min';
}

String _fastingBucketName(FastingBucket bucket) => switch (bucket) {
  FastingBucket.beforeDawn => 'Before dawn',
  FastingBucket.duringFast => 'During the fast',
  FastingBucket.afterSunset => 'After sunset',
};

bool _isZeroDay(WellnessDay day) =>
    day.habitScore == 0 &&
    day.waterMl == 0 &&
    day.steps == 0 &&
    day.exerciseLabel == null;

String _waterSemantics(WellnessDay day) {
  final int goal = day.waterGoalMl ?? 0;
  final int percent = goal <= 0 ? 0 : (day.waterMl / goal * 100).round();
  return 'Water, ${formatThousands(day.waterMl)} of '
      '${formatThousands(goal)} millilitres, $percent percent';
}

String _stepsSemantics(WellnessDay day) {
  final int percent = day.stepGoal <= 0
      ? 0
      : (day.steps / day.stepGoal * 100).round();
  return 'Steps, ${formatThousands(day.steps)} of '
      '${formatThousands(day.stepGoal)} steps, $percent percent';
}
