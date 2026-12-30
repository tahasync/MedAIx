import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tahasync_medaix/theme/app_theme.dart';

double _contrast(Color a, Color b) {
  final x = a.computeLuminance();
  final y = b.computeLuminance();
  return (math.max(x, y) + 0.05) / (math.min(x, y) + 0.05);
}

void main() {
  for (final entry in {
    'light': AppColors.light,
    'dark': AppColors.dark,
  }.entries) {
    test('${entry.key} text meets 4.5:1 on standard surfaces', () {
      final c = entry.value;
      for (final foreground in [c.text, c.muted]) {
        for (final background in [c.background, c.surface, c.surface2]) {
          expect(_contrast(foreground, background), greaterThanOrEqualTo(4.5));
        }
      }
      expect(_contrast(c.onPrimary, c.primary), greaterThanOrEqualTo(4.5));
    });
  }
}
