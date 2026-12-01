/// Theme tokens for clay surface depth and the four semantic accent pairs.
library;

import 'package:material_ui/material_ui.dart';

import 'app_colors.dart';

enum ClayDepth { flat, calm, raised, pressed }

@immutable
class ClayTokens extends ThemeExtension<ClayTokens> {
  const ClayTokens({
    required this.isDark,
    required this.calmShadows,
    required this.raisedShadows,
    required this.pressedShadows,
    required this.rim,
  });

  final bool isDark;
  final List<BoxShadow> calmShadows;
  final List<BoxShadow> raisedShadows;
  final List<BoxShadow> pressedShadows;

  /// Translucent highlight blended over a raised dark surface.
  final Color rim;

  static ClayTokens forColors(AppColors colors) {
    if (colors.isDark) {
      return const ClayTokens(
        isDark: true,
        calmShadows: <BoxShadow>[],
        raisedShadows: <BoxShadow>[],
        pressedShadows: <BoxShadow>[],
        rim: Color.fromRGBO(255, 255, 255, 0.08),
      );
    }
    return ClayTokens(
      isDark: false,
      calmShadows: <BoxShadow>[
        BoxShadow(
          color: Brand.ink.withValues(alpha: 0.14),
          offset: const Offset(2, 3),
          blurRadius: 8,
        ),
        BoxShadow(
          color: Colors.white.withValues(alpha: 0.70),
          offset: const Offset(-2, -2),
          blurRadius: 6,
        ),
      ],
      raisedShadows: <BoxShadow>[
        BoxShadow(
          color: Brand.ink.withValues(alpha: 0.18),
          offset: const Offset(7, 9),
          blurRadius: 18,
        ),
        BoxShadow(
          color: Colors.white.withValues(alpha: 0.80),
          offset: const Offset(-6, -6),
          blurRadius: 14,
        ),
      ],
      pressedShadows: <BoxShadow>[
        BoxShadow(
          color: Brand.ink.withValues(alpha: 0.14),
          offset: const Offset(2, 3),
          blurRadius: 6,
        ),
        BoxShadow(
          color: Colors.white.withValues(alpha: 0.70),
          offset: const Offset(-2, -2),
          blurRadius: 5,
        ),
      ],
      rim: const Color.fromRGBO(255, 255, 255, 0.08),
    );
  }

  List<BoxShadow> shadowsFor(ClayDepth depth) {
    if (isDark) return const <BoxShadow>[];
    return switch (depth) {
      ClayDepth.flat => const <BoxShadow>[],
      ClayDepth.calm => calmShadows,
      ClayDepth.raised => raisedShadows,
      ClayDepth.pressed => pressedShadows,
    };
  }

  @override
  ClayTokens copyWith({
    bool? isDark,
    List<BoxShadow>? calmShadows,
    List<BoxShadow>? raisedShadows,
    List<BoxShadow>? pressedShadows,
    Color? rim,
  }) => ClayTokens(
    isDark: isDark ?? this.isDark,
    calmShadows: calmShadows ?? this.calmShadows,
    raisedShadows: raisedShadows ?? this.raisedShadows,
    pressedShadows: pressedShadows ?? this.pressedShadows,
    rim: rim ?? this.rim,
  );

  @override
  ClayTokens lerp(ThemeExtension<ClayTokens>? other, double t) {
    if (other is! ClayTokens) return this;
    List<BoxShadow> mixShadows(List<BoxShadow> a, List<BoxShadow> b) {
      if (a.length != b.length) return t < 0.5 ? a : b;
      return List<BoxShadow>.generate(
        a.length,
        (index) => BoxShadow.lerp(a[index], b[index], t)!,
        growable: false,
      );
    }

    return ClayTokens(
      isDark: t < 0.5 ? isDark : other.isDark,
      calmShadows: mixShadows(calmShadows, other.calmShadows),
      raisedShadows: mixShadows(raisedShadows, other.raisedShadows),
      pressedShadows: mixShadows(pressedShadows, other.pressedShadows),
      rim: Color.lerp(rim, other.rim, t)!,
    );
  }
}

@immutable
class ClayAccent {
  const ClayAccent({required this.tint, required this.ink});

  final Color tint;
  final Color ink;

  ClayAccent copyWith({Color? tint, Color? ink}) =>
      ClayAccent(tint: tint ?? this.tint, ink: ink ?? this.ink);

  ClayAccent lerp(ClayAccent other, double t) => ClayAccent(
    tint: Color.lerp(tint, other.tint, t)!,
    ink: Color.lerp(ink, other.ink, t)!,
  );
}

@immutable
class ClayAccents extends ThemeExtension<ClayAccents> {
  const ClayAccents({
    required this.water,
    required this.steps,
    required this.movement,
    required this.note,
  });

  final ClayAccent water;
  final ClayAccent steps;
  final ClayAccent movement;
  final ClayAccent note;

  static const ClayAccents light = ClayAccents(
    water: ClayAccent(tint: Color(0xFFDCE4F5), ink: Color(0xFF1F3A73)),
    steps: ClayAccent(tint: Color(0xFFD9EBE3), ink: Color(0xFF14573F)),
    movement: ClayAccent(tint: Color(0xFFF4DFD8), ink: Color(0xFF7A3420)),
    note: ClayAccent(tint: Color(0xFFEBDDE8), ink: Color(0xFF5E2E56)),
  );

  static const ClayAccents dark = ClayAccents(
    water: ClayAccent(tint: Color(0xFF1F2B4A), ink: Color(0xFFB9C6F5)),
    steps: ClayAccent(tint: Color(0xFF15372F), ink: Color(0xFF9BE0C4)),
    movement: ClayAccent(tint: Color(0xFF40251F), ink: Color(0xFFF2B9A6)),
    note: ClayAccent(tint: Color(0xFF35263A), ink: Color(0xFFE6BDD9)),
  );

  @override
  ClayAccents copyWith({
    ClayAccent? water,
    ClayAccent? steps,
    ClayAccent? movement,
    ClayAccent? note,
  }) => ClayAccents(
    water: water ?? this.water,
    steps: steps ?? this.steps,
    movement: movement ?? this.movement,
    note: note ?? this.note,
  );

  @override
  ClayAccents lerp(ThemeExtension<ClayAccents>? other, double t) {
    if (other is! ClayAccents) return this;
    return ClayAccents(
      water: water.lerp(other.water, t),
      steps: steps.lerp(other.steps, t),
      movement: movement.lerp(other.movement, t),
      note: note.lerp(other.note, t),
    );
  }
}

extension ClayThemeContext on BuildContext {
  ClayTokens get clay => Theme.of(this).extension<ClayTokens>()!;
  ClayAccents get accents => Theme.of(this).extension<ClayAccents>()!;
}
