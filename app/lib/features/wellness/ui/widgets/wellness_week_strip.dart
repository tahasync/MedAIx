/// Seven compact, read-only summaries for the signed-in user's current week.
library;

import 'package:material_ui/material_ui.dart';

import '../../../../theme/app_theme.dart';
import '../../data/wellness_repository.dart';

class WellnessWeekStrip extends StatelessWidget {
  const WellnessWeekStrip({
    super.key,
    required this.days,
    required this.loading,
    required this.onDaySelected,
    this.fastingDates = const <String>{},
  });

  final List<WellnessDay> days;
  final bool loading;
  final ValueChanged<WellnessDay> onDaySelected;
  final Set<String> fastingDates;

  @override
  Widget build(BuildContext context) {
    if (days.length != 7) {
      if (!loading) return const SizedBox.shrink();
      return const _WeekLoading();
    }

    final List<WellnessDay> orderedDays = List<WellnessDay>.of(days)
      ..sort((WellnessDay first, WellnessDay second) {
        final DateTime? firstDate = DateTime.tryParse(first.date ?? '');
        final DateTime? secondDate = DateTime.tryParse(second.date ?? '');
        if (firstDate == null || secondDate == null) return 0;
        return firstDate.compareTo(secondDate);
      });
    final int loggedDays = orderedDays.where(_hasEntries).length;
    final String today = orderedDays.last.date ?? '';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (final WellnessDay day in orderedDays)
                _WeekDayButton(
                  day: day,
                  today: day.date == today,
                  fastingDay: fastingDates.contains(day.date),
                  onTap: () => onDaySelected(day),
                ),
            ],
          ),
        ),
        const SizedBox(height: AppSpace.xs),
        Text(
          '$loggedDays of 7 days logged this week',
          textAlign: TextAlign.center,
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: context.colors.muted),
        ),
      ],
    );
  }

  bool _hasEntries(WellnessDay day) =>
      day.waterMl > 0 || day.steps > 0 || day.exerciseLabel != null;
}

class _WeekDayButton extends StatelessWidget {
  const _WeekDayButton({
    required this.day,
    required this.today,
    required this.onTap,
    required this.fastingDay,
  });

  final WellnessDay day;
  final bool today;
  final VoidCallback onTap;
  final bool fastingDay;

  @override
  Widget build(BuildContext context) {
    final int weekday = DateTime.tryParse(day.date ?? '')?.weekday ?? 1;
    final String name = _weekdayNames[weekday - 1];
    final int score = day.habitScore;
    final bool goalReached = score >= 100 && !fastingDay;
    final Color color = context.colors.primary;
    return Semantics(
      button: true,
      selected: today,
      label:
          (today ? "$name, selected, " : "$name, ") +
          (fastingDay
              ? 'Fasting day, goals paused'
              : '$score percent${goalReached ? ', goal reached' : ''}'),
      child: ExcludeSemantics(
        child: InkWell(
          onTap: onTap,
          borderRadius: AppRadius.navAll,
          child: SizedBox(
            width: 48,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 48,
                  child: Center(
                    child: SizedBox.square(
                      dimension: 30,
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          CustomPaint(
                            size: const Size.square(30),
                            painter: _WeekRingPainter(
                              progress: score / 100,
                              track: context.colors.surface2,
                              outer: context.colors.ok,
                              fill: color,
                              fastingDay: fastingDay,
                            ),
                          ),
                          if (goalReached)
                            Positioned(
                              top: -AppSpace.xxs,
                              right: -AppSpace.xxs,
                              child: Container(
                                width: AppSize.iconSmall,
                                height: AppSize.iconSmall,
                                decoration: BoxDecoration(
                                  color: context.colors.surface,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: context.colors.primary,
                                  ),
                                ),
                                child: Icon(
                                  Icons.check_rounded,
                                  size: AppSize.iconTiny,
                                  color: context.colors.primary,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: AppSpace.xxs),
                Container(
                  width: AppSpace.xs,
                  height: AppSpace.xs,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: day.checkIn == null
                        ? Colors.transparent
                        : context.colors.primary,
                  ),
                ),
                const SizedBox(height: AppSpace.xxs),
                Container(
                  constraints: const BoxConstraints(
                    minWidth: 34,
                    minHeight: 24,
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: AppSpace.xs),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: today ? color : Colors.transparent,
                    borderRadius: AppRadius.pill,
                    border: today ? Border.all(color: color, width: 1.5) : null,
                  ),
                  child: Text(
                    _weekdayLabels[weekday - 1],
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: today
                          ? context.colors.onPrimary
                          : context.colors.muted,
                      fontWeight: today ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _WeekRingPainter extends CustomPainter {
  const _WeekRingPainter({
    required this.progress,
    required this.track,
    required this.outer,
    required this.fill,
    required this.fastingDay,
  });

  final double progress;
  final Color track;
  final Color outer;
  final Color fill;
  final bool fastingDay;

  @override
  void paint(Canvas canvas, Size size) {
    final double outerStroke = size.shortestSide * 0.12;
    final Offset center = size.center(Offset.zero);
    final Paint outerPaint = Paint()
      ..color = outer
      ..style = PaintingStyle.stroke
      ..strokeWidth = outerStroke;
    canvas.drawCircle(
      center,
      (size.shortestSide - outerStroke) / 2,
      outerPaint,
    );

    final double innerSide = size.shortestSide * 0.55;
    final Rect innerBounds = Rect.fromCenter(
      center: center,
      width: innerSide,
      height: innerSide,
    );
    final double innerStroke = outerStroke * 0.75;
    final Rect arcBounds = innerBounds.deflate(innerStroke / 2);
    final Paint innerTrackPaint = Paint()
      ..color = track
      ..style = PaintingStyle.stroke
      ..strokeWidth = innerStroke;
    final Paint progressPaint = Paint()
      ..color = fill
      ..style = PaintingStyle.stroke
      ..strokeWidth = innerStroke
      ..strokeCap = StrokeCap.round;
    if (fastingDay) {
      const int segments = 12;
      const double segment = 6.28318530718 / segments * 0.55;
      const double gap = 6.28318530718 / segments;
      for (int index = 0; index < segments; index++) {
        canvas.drawArc(
          arcBounds,
          -1.57079632679 + gap * index,
          segment,
          false,
          progressPaint,
        );
      }
      return;
    }
    canvas.drawCircle(
      innerBounds.center,
      innerBounds.width / 2,
      innerTrackPaint,
    );
    if (progress > 0) {
      canvas.drawArc(
        arcBounds,
        -1.57079632679,
        6.28318530718 * progress.clamp(0.0, 1.0),
        false,
        progressPaint,
      );
    }
  }

  @override
  bool shouldRepaint(_WeekRingPainter oldDelegate) =>
      progress != oldDelegate.progress ||
      track != oldDelegate.track ||
      outer != oldDelegate.outer ||
      fill != oldDelegate.fill ||
      fastingDay != oldDelegate.fastingDay;
}

class _WeekLoading extends StatelessWidget {
  const _WeekLoading();

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          for (int index = 0; index < 7; index++)
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: context.colors.surface2,
              ),
            ),
        ],
      ),
      const SizedBox(height: AppSpace.xs),
      Text(
        'Loading this week',
        style: Theme.of(
          context,
        ).textTheme.bodySmall?.copyWith(color: context.colors.muted),
      ),
    ],
  );
}

const List<String> _weekdayNames = <String>[
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

const List<String> _weekdayLabels = <String>[
  'Mon',
  'Tue',
  'Wed',
  'Thu',
  'Fri',
  'Sat',
  'Sun',
];
