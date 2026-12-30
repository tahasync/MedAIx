/// The only widget that paints Soft Clay surface depth.
library;

import 'package:material_ui/material_ui.dart';

import 'app_colors.dart';
import 'app_tokens.dart';
import 'clay_tokens.dart';

class ClaySurface extends StatelessWidget {
  const ClaySurface({
    super.key,
    required this.child,
    this.depth = ClayDepth.raised,
    this.fill,
    this.borderRadius = AppRadius.cardAll,
  });

  final Widget child;
  final ClayDepth depth;
  final Color? fill;
  final BorderRadiusGeometry borderRadius;

  @override
  Widget build(BuildContext context) {
    final AppColors colors = context.colors;
    final ClayTokens clay = context.clay;
    final Color base =
        fill ?? (depth == ClayDepth.pressed ? colors.surface2 : colors.surface);
    final bool isRaisedDark = clay.isDark && depth == ClayDepth.raised;
    final Color rim = Color.alphaBlend(clay.rim, base);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: base,
        borderRadius: borderRadius,
        boxShadow: clay.shadowsFor(depth),
        gradient: clay.isDark || depth == ClayDepth.flat
            ? null
            : LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: <Color>[
                  Color.lerp(base, Colors.white, 0.06)!,
                  Color.lerp(base, Brand.ink, 0.03)!,
                ],
              ),
        border: isRaisedDark
            ? Border(
                top: BorderSide(color: rim),
                left: BorderSide(color: rim),
              )
            : !clay.isDark && depth != ClayDepth.flat
            ? Border.fromBorderSide(BorderSide(color: colors.hairline))
            : null,
      ),
      child: child,
    );
  }
}
