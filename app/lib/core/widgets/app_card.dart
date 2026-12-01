import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';
import '../../theme/clay_surface.dart';
import 'pressable.dart';

/// Which tone a card uses for its fill.
enum CardTone { surface, raised }

/// Shared clay card with explicit depth and optional semantic accent.
class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.tone = CardTone.surface,
    this.depth = ClayDepth.calm,
    this.accent,
    this.padding = const EdgeInsets.all(AppSpace.xxl),
    this.onTap,
    this.semanticLabel,
    this.color,
  });

  final Widget child;
  final CardTone tone;
  final ClayDepth depth;
  final ClayAccent? accent;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final String? semanticLabel;

  /// Overrides the tone colour. Reserved for QR paper and similar surfaces.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final Color fill =
        color ??
        accent?.tint ??
        (tone == CardTone.raised ? colors.surface2 : colors.surface);
    final bool calmOrFlat = depth == ClayDepth.calm || depth == ClayDepth.flat;

    Widget body = Padding(padding: padding, child: child);
    if (onTap != null) {
      body = InkWell(
        onTap: onTap,
        borderRadius: AppRadius.cardAll,
        child: body,
      );
    }
    body = Material(
      color: Colors.transparent,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: AppRadius.cardAll,
        side: calmOrFlat && !colors.isDark
            ? BorderSide(color: colors.hairline)
            : BorderSide.none,
      ),
      child: body,
    );

    Widget card = ClaySurface(depth: depth, fill: fill, child: body);
    if (onTap != null) card = Pressable(child: card);
    if (semanticLabel != null || onTap != null) {
      card = Semantics(
        button: onTap != null,
        label: semanticLabel,
        container: true,
        child: card,
      );
    }
    return card;
  }
}

/// A compact icon-and-label marker above card titles.
class CardTag extends StatelessWidget {
  const CardTag({
    super.key,
    required this.icon,
    required this.label,
    this.color,
  });

  final IconData icon;
  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final Color fg = color ?? context.colors.text;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.md),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ExcludeSemantics(
            child: Icon(icon, size: AppSize.iconSmall, color: fg),
          ),
          const SizedBox(width: AppSpace.sm),
          Flexible(
            child: Text(
              label,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w600,
                color: fg,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
