/// Bento tile for one Wellness habit.
library;

import 'package:material_ui/material_ui.dart';

import '../../../../core/widgets/widgets.dart';
import '../../../../theme/app_theme.dart';
import '../../../../theme/clay_surface.dart';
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
    this.equalActions = false,
    this.accent,
    this.sourceLabel,
    this.syncAttempt,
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
  final bool equalActions;
  final ClayAccent? accent;
  final String? sourceLabel;
  final DateTime? syncAttempt;

  @override
  Widget build(BuildContext context) {
    final TextTheme text = Theme.of(context).textTheme;
    final c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            IconTile(icon: icon, accent: accent),
            const SizedBox(width: AppSpace.sm),
            Expanded(
              child: Text(
                title,
                style: text.titleSmall?.copyWith(color: accent?.ink),
              ),
            ),
          ],
        ),
        if (sourceLabel != null && sourceLabel!.isNotEmpty) ...[
          const SizedBox(height: AppSpace.xs),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              style: TextButton.styleFrom(
                backgroundColor: c.surface2,
                shape: const StadiumBorder(),
                side: BorderSide(color: c.hairline),
              ),
              onPressed: () => showDialog<void>(
                context: context,
                builder: (dialogContext) {
                  final dates = MaterialLocalizations.of(dialogContext);
                  final time = syncAttempt?.toLocal();
                  return AlertDialog(
                    title: const Text('Sync details'),
                    content: Text(
                      'Latest Health Connect source: $sourceLabel\nDaily totals may include manual entries.\nLast sync attempt: ${time == null ? 'Not available' : "${dates.formatMediumDate(time)} ${dates.formatTimeOfDay(TimeOfDay.fromDateTime(time))}"}',
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.of(dialogContext).pop(),
                        child: const Text('Close'),
                      ),
                    ],
                  );
                },
              ),
              icon: const Icon(Icons.info_outline, size: 16),
              label: Text('Last sync · ${_shortSource(sourceLabel!)}'),
            ),
          ),
        ],
        const SizedBox(height: AppSpace.sm),
        Text(
          value,
          style: value.length > 20 ? text.titleMedium : text.titleLarge,
        ),
        if (detail.isNotEmpty) ...[
          const SizedBox(height: AppSpace.xxs),
          ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: equalActions
                  ? MediaQuery.textScalerOf(
                          context,
                        ).scale(text.bodySmall?.fontSize ?? 12) *
                        (text.bodySmall?.height ?? 1.3) *
                        2
                  : 0,
            ),
            child: Text(
              detail,
              style: text.bodySmall?.copyWith(color: c.muted),
            ),
          ),
        ],
        if (fluidLimit && !equalActions) ...[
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
            fillColor: accent?.ink,
          ),
        ],
        if (progress == null && equalActions) ...[
          const SizedBox(height: AppSpace.sm),
          const SizedBox(height: AppSize.wellnessProgressBar),
        ],
        if (goalReached && !equalActions) ...[
          const SizedBox(height: AppSpace.sm),
          if (accent == null)
            const StatusLabel(status: ValueStatus.ok, text: 'Goal reached')
          else
            ClaySurface(
              depth: ClayDepth.flat,
              fill: c.surface,
              borderRadius: AppRadius.pill,
              child: const Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: AppSpace.md,
                  vertical: AppSpace.xs,
                ),
                child: StatusLabel(
                  status: ValueStatus.ok,
                  text: 'Goal reached',
                ),
              ),
            ),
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
          equalWidth: equalActions,
          fixedWidth: 64,
        ),
        if (fluidLimit && equalActions) ...[
          const SizedBox(height: AppSpace.xs),
          Text(
            'Your care plan sets a fluid limit.',
            style: text.bodySmall?.copyWith(color: c.muted),
          ),
        ],
        if (goalReached && equalActions) ...[
          const SizedBox(height: AppSpace.sm),
          const StatusLabel(status: ValueStatus.ok, text: 'Goal reached'),
        ],
      ],
    );
  }
}

String _shortSource(String source) {
  final value = source.toLowerCase();
  if (value.contains('watch') ||
      value.contains('wear os') ||
      value.contains('wearos')) {
    return 'Watch';
  }
  if (value.contains('phone')) return 'Phone';
  return 'Health Connect';
}
