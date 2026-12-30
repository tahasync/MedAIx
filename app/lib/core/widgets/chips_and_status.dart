import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';
import '../../theme/clay_surface.dart';
import 'pressable.dart';

/// Mockup `.ch`: 34 high pill on `surface2`; selected = primary fill with
/// `onPrimary` text and a check mark. [large] makes it the 44 high main
/// control (duration pickers).
class AppChip extends StatelessWidget {
  const AppChip({
    super.key,
    required this.label,
    this.selected = false,
    this.onTap,
    this.icon,
    this.large = false,
    this.expand = false,
    this.showCheck = true,
    this.semanticsLabel,
    this.minHeight,
    this.tapHaptic = false,
    this.compact = false,
    this.dense = false,
    this.maxLines = 1,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;

  /// Leading icon when not selected (e.g. "+ Add").
  final IconData? icon;
  final bool large;

  /// Fill the available width (row of equal chips).
  final bool expand;

  /// Show a check mark when selected.
  final bool showCheck;
  final String? semanticsLabel;
  final double? minHeight;
  final bool tapHaptic;
  final bool compact;

  /// Allows compact equal-width dashboard chips to fit inside narrow tiles.
  final bool dense;
  final int? maxLines;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final Color bg = selected ? c.primary : c.surface2;
    final Color fg = selected ? c.onPrimary : c.text;
    final IconData? leading = selected && showCheck ? LucideIcons.check : icon;

    void activate() {
      if (onTap == null) return;
      playHaptic(
        context,
        (haptics) => tapHaptic ? haptics.tap() : haptics.select(),
      );
      onTap!();
    }

    final Widget content = Row(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (leading != null) ...[
          ExcludeSemantics(
            child: Icon(leading, size: AppSize.iconTiny, color: fg),
          ),
          const SizedBox(width: AppSpace.sm),
        ],
        Flexible(
          child: Text(
            label,
            maxLines: maxLines,
            overflow: maxLines == null
                ? TextOverflow.visible
                : TextOverflow.ellipsis,
            style:
                (compact
                        ? Theme.of(context).textTheme.labelSmall
                        : Theme.of(context).textTheme.labelMedium)
                    ?.copyWith(color: fg),
          ),
        ),
      ],
    );

    final Widget surface = ClaySurface(
      depth: ClayDepth.raised,
      fill: bg,
      borderRadius: AppRadius.pill,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minHeight: minHeight ?? (large ? AppSize.chipLarge : AppSize.chip),
        ),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? AppSpace.xxs : AppSize.chipPaddingX,
          ),
          child: Center(widthFactor: 1, heightFactor: 1, child: content),
        ),
      ),
    );

    return Semantics(
      button: onTap != null,
      selected: selected,
      label: semanticsLabel ?? label,
      excludeSemantics: true,
      onTap: onTap == null ? null : activate,
      child: Pressable(
        enabled: onTap != null,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap == null ? null : activate,
          child: ConstrainedBox(
            constraints: BoxConstraints(minWidth: dense ? 0 : AppSize.button),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: dense ? AppSize.buttonSmall : AppSize.button,
              ),
              child: expand
                  ? SizedBox(width: double.infinity, child: surface)
                  : Center(widthFactor: 1, child: surface),
            ),
          ),
        ),
      ),
    );
  }
}

/// Meaning of a value or a report, used by [StatusLabel] and list rows.
enum ValueStatus { ok, warn, error, neutral }

extension ValueStatusX on ValueStatus {
  IconData get icon => switch (this) {
    ValueStatus.ok => LucideIcons.check,
    ValueStatus.warn => LucideIcons.alertTriangle,
    ValueStatus.error => LucideIcons.alertTriangle,
    ValueStatus.neutral => LucideIcons.info,
  };

  Color color(AppColors c) => switch (this) {
    ValueStatus.ok => c.ok,
    ValueStatus.warn => c.warn,
    ValueStatus.error => c.error,
    ValueStatus.neutral => c.muted,
  };
}

/// Mockup `.st`: icon + word in the status colour. Status is never carried
/// by colour alone — the icon and the word always travel with it.
class StatusLabel extends StatelessWidget {
  const StatusLabel({
    super.key,
    required this.status,
    required this.text,
    this.wrap = false,
  });

  final ValueStatus status;
  final String text;
  final bool wrap;

  @override
  Widget build(BuildContext context) {
    final Color fg = status.color(context.colors);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ExcludeSemantics(
          child: Icon(status.icon, size: AppSize.statusIcon, color: fg),
        ),
        const SizedBox(width: 5),
        Flexible(
          child: Text(
            text,
            maxLines: wrap ? null : 1,
            softWrap: wrap,
            overflow: wrap ? TextOverflow.visible : TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              fontWeight: AppType.statusWeight,
              color: fg,
            ),
          ),
        ),
      ],
    );
  }
}
