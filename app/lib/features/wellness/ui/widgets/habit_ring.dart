/// Accessible animated ring for the Wellness habit score.
library;

import 'package:material_ui/material_ui.dart';

import '../../../../theme/app_theme.dart';

class HabitRing extends StatelessWidget {
  const HabitRing({
    super.key,
    required this.value,
    required this.semanticLabel,
    required this.center,
  });

  final double value;
  final String semanticLabel;
  final Widget center;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      container: true,
      image: true,
      label: semanticLabel,
      child: SizedBox.square(
        dimension: AppSize.habitRing,
        child: TweenAnimationBuilder<double>(
          tween: Tween<double>(begin: 0, end: value.clamp(0.0, 1.0)),
          duration: AppMotion.of(context, AppMotion.normal),
          curve: AppMotion.curve,
          builder: (context, progress, _) => CustomPaint(
            painter: _HabitRingPainter(
              value: progress,
              track: c.surface2,
              fill: c.primary,
              stroke: AppSize.habitRingStroke,
            ),
            child: Center(child: ExcludeSemantics(child: center)),
          ),
        ),
      ),
    );
  }
}

class _HabitRingPainter extends CustomPainter {
  const _HabitRingPainter({
    required this.value,
    required this.track,
    required this.fill,
    required this.stroke,
  });

  final double value;
  final Color track;
  final Color fill;
  final double stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final Rect arc = (Offset.zero & size).deflate(stroke / 2);
    final Paint trackPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..color = track;
    final Paint fillPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..color = fill;
    canvas.drawArc(arc, 0, 6.283185307, false, trackPaint);
    canvas.drawArc(arc, -1.5707963, 6.283185307 * value, false, fillPaint);
  }

  @override
  bool shouldRepaint(covariant _HabitRingPainter old) =>
      old.value != value || old.track != track || old.fill != fill;
}
