/// Hero card for the daily Wellness score.
library;

import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/widgets/widgets.dart';
import '../../../../theme/app_theme.dart';
import '../../data/wellness_repository.dart';
import 'habit_ring.dart';

class WellnessHero extends StatelessWidget {
  const WellnessHero({
    super.key,
    required this.day,
    required this.isZero,
    this.fastingDay = false,
    this.nextAction,
    this.onNextAction,
    this.actionLabel,
  });

  final WellnessDay day;
  final bool isZero;
  final bool fastingDay;
  final String? nextAction;
  final VoidCallback? onNextAction;
  final String? actionLabel;

  @override
  Widget build(BuildContext context) {
    final TextTheme text = Theme.of(context).textTheme;
    final c = context.colors;
    final int score = day.habitScore;
    if (fastingDay) {
      return AppCard(
        depth: ClayDepth.calm,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Fasting day', style: text.titleLarge),
            const SizedBox(height: AppSpace.xs),
            Text('Habit goals are paused today.', style: text.bodyMedium),
            const SizedBox(height: AppSpace.xs),
            Text(
              'Follow your doctor’s advice about fasting. If you feel unwell, contact your doctor.',
              style: text.bodySmall?.copyWith(color: c.muted),
            ),
          ],
        ),
      );
    }
    final Widget ring = HabitRing(
      value: score / 100,
      semanticLabel: isZero
          ? 'Habit score, start your day'
          : 'Habit score, $score percent',
      center: isZero
          ? Icon(LucideIcons.droplet, size: AppSize.emptyIcon, color: c.primary)
          : Text('$score%', style: text.titleLarge),
    );
    final Widget summary = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          isZero
              ? 'Start your day'
              : nextAction == null
              ? 'Habit score'
              : 'Next best action',
          style: text.titleLarge,
        ),
        const SizedBox(height: AppSpace.xs),
        Text(
          nextAction ??
              (isZero ? 'Start with a glass of water.' : day.nextStep),
          style: text.bodyMedium,
        ),
      ],
    );
    final Widget disclaimer = Text(
      'Based on habits you log here; it is not a health assessment.',
      style: text.bodySmall?.copyWith(color: c.muted),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final bool stacked =
            constraints.maxWidth < 340 ||
            MediaQuery.textScalerOf(context).scale(1) >= 1.5;
        return AppCard(
          depth: ClayDepth.raised,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  ring,
                  const SizedBox(width: AppSpace.lg),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        summary,
                        if (onNextAction != null && actionLabel != null) ...[
                          const SizedBox(height: AppSpace.sm),
                          AppChip(
                            label: actionLabel!,
                            semanticsLabel: actionLabel!,
                            selected: true,
                            showCheck: false,
                            compact: true,
                            tapHaptic: true,
                            onTap: onNextAction,
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              if (stacked) const SizedBox(height: AppSpace.lg),
              disclaimer,
            ],
          ),
        );
      },
    );
  }
}
