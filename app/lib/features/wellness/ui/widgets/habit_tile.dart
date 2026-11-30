/// Bento tile for one Wellness habit.
library;

import 'package:material_ui/material_ui.dart';

import '../../../../core/widgets/widgets.dart';
import '../../../../theme/app_theme.dart';
import 'quick_add_chips.dart';

class HabitTile extends StatelessWidget {
  const HabitTile({
    super.key,
    required this.icon,
    required this.title,
    required this.value,
    required this.detail,
    required this.actions,
    this.progress,
    this.progressLabel,
    this.goalReached = false,
    this.fluidLimit = false,
    this.pendingSync = false,
    this.pairedActions = false,
  });

  final IconData icon;
  final String title;
  final String value;
  final String detail;
  final List<QuickAddOption> actions;
  final double? progress;
  final String? progressLabel;
  final bool goalReached;
  final bool fluidLimit;
  final bool pendingSync;
  final bool pairedActions;

  @override
  Widget build(BuildContext context) {
    final TextTheme text = Theme.of(context).textTheme;
    final c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            IconTile(icon: icon),
            const SizedBox(width: AppSpace.sm),
            Expanded(child: Text(title, style: text.titleSmall)),
          ],
        ),
        const SizedBox(height: AppSpace.sm),
        Text(
          value,
          style: value.length > 20 ? text.titleMedium : text.titleLarge,
        ),
        if (detail.isNotEmpty) ...[
          const SizedBox(height: AppSpace.xxs),
          Text(detail, style: text.bodySmall?.copyWith(color: c.muted)),
        ],
        if (fluidLimit) ...[
          const SizedBox(height: AppSpace.xs),
          Text(
            'Your care plan sets a fluid limit.',
            style: text.bodySmall?.copyWith(color: c.muted),
          ),
        ],
        if (progress != null) ...[
          const SizedBox(height: AppSpace.sm),
          ProgressBar(
            value: progress!,
            height: AppSize.wellnessProgressBar,
            semanticLabel: progressLabel,
          ),
        ],
        if (goalReached) ...[
          const SizedBox(height: AppSpace.sm),
          const StatusLabel(status: ValueStatus.ok, text: 'Goal reached'),
        ],
        if (pendingSync) ...[
          const SizedBox(height: AppSpace.xs),
          Text(
            'Saved on this device',
            style: text.bodySmall?.copyWith(color: c.muted),
          ),
        ],
        const SizedBox(height: AppSpace.md),
        QuickAddChips(
          options: actions,
          pairedActions: pairedActions,
          fixedWidth: 64,
        ),
      ],
    );
  }
}
