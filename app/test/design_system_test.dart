/// Design-system guards (docs/design-system.md §7): the palette matches
/// the mockup exactly, text/background pairs clear WCAG AA in both themes,
/// interactive components meet the 48 dp hit target, and `lib/` keeps blur
/// prohibited and clay/shimmer effects restricted to their theme/loaders.
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tahasync_medaix/core/widgets/widgets.dart';
import 'package:tahasync_medaix/theme/ai_surface.dart';
import 'package:tahasync_medaix/theme/app_theme.dart';
import 'package:tahasync_medaix/theme/clay_surface.dart';

import 'support/test_app.dart';

double _contrast(Color a, Color b) {
  final double la = a.computeLuminance();
  final double lb = b.computeLuminance();
  final double light = la > lb ? la : lb;
  final double dark = la > lb ? lb : la;
  return (light + 0.05) / (dark + 0.05);
}

String _hex(Color c) =>
    '#${c.toARGB32().toRadixString(16).padLeft(8, '0').substring(2).toUpperCase()}';

void main() {
  group('palette drift guard', () {
    const Map<String, String> dark = <String, String>{
      'background': '#0E0D15',
      'surface': '#1E1D2B',
      'surface2': '#2A293C',
      'surfaceModal': '#353449',
      'primary': '#B4BDEE',
      'onPrimary': '#0E0D15',
      'text': '#F1EEF4',
      'muted': '#B2AEC3',
      'ai': '#E6B8DC',
      'aiFill': '#9B4A8B',
      'onAiFill': '#FFFFFF',
      'ok': '#6FCFAE',
      'warn': '#E7B65C',
      'error': '#F58C9A',
      'hairline': '#383750',
      'outlineStrong': '#8E8AA6',
    };
    const Map<String, String> light = <String, String>{
      'background': '#EFEAEB',
      'surface': '#FCFAFA',
      'surface2': '#E4DEE2',
      'surfaceModal': '#FFFFFF',
      'primary': '#182346',
      'onPrimary': '#FFFFFF',
      'text': '#15131C',
      'muted': '#5B566A',
      'ai': '#7E3B70',
      'aiFill': '#7E3B70',
      'onAiFill': '#FFFFFF',
      'ok': '#17694F',
      'warn': '#7F5200',
      'error': '#A8243B',
      'hairline': '#DDD6DB',
      'outlineStrong': '#767084',
    };

    Map<String, Color> tokens(AppColors c) => <String, Color>{
      'background': c.background,
      'surface': c.surface,
      'surface2': c.surface2,
      'surfaceModal': c.surfaceModal,
      'primary': c.primary,
      'onPrimary': c.onPrimary,
      'text': c.text,
      'muted': c.muted,
      'ok': c.ok,
      'warn': c.warn,
      'error': c.error,
      'hairline': c.hairline,
      'outlineStrong': c.outlineStrong,
      'ai': c.ai,
      'aiFill': c.aiFill,
      'onAiFill': c.onAiFill,
    };

    test('dark tokens match docs/design-system.md §2', () {
      final Map<String, Color> t = tokens(AppColors.dark);
      for (final entry in dark.entries) {
        expect(_hex(t[entry.key]!), entry.value, reason: entry.key);
      }
    });

    test('light tokens match docs/design-system.md §2', () {
      final Map<String, Color> t = tokens(AppColors.light);
      for (final entry in light.entries) {
        expect(_hex(t[entry.key]!), entry.value, reason: entry.key);
      }
    });

    test('brand palette is the locked five', () {
      expect(_hex(Brand.ink), '#0E0D15');
      expect(_hex(Brand.navy), '#182346');
      expect(_hex(Brand.steel), '#3D5387');
      expect(_hex(Brand.slate), '#7C83AD');
      expect(_hex(Brand.mauve), '#BFA9BA');
    });

    test('automated action glow uses the plum fill', () {
      expect(AppColors.dark.aiGlow.toARGB32(), 0x409B4A8B);
      expect(AppColors.light.aiGlow.toARGB32(), 0x409B4A8B);
    });

    test('clay extensions are registered and interpolate', () {
      final ClayTokens light = AppTheme.light.extension<ClayTokens>()!;
      final ClayTokens dark = AppTheme.dark.extension<ClayTokens>()!;
      expect(light.isDark, isFalse);
      expect(light.raisedShadows, hasLength(2));
      expect(dark.isDark, isTrue);
      expect(dark.calmShadows, isEmpty);
      expect(dark.raisedShadows, isEmpty);
      expect(dark.pressedShadows, isEmpty);
      expect(light.copyWith(isDark: true).isDark, isTrue);
      expect(light.lerp(dark, 0).rim, light.rim);
      expect(light.lerp(dark, 1).rim, dark.rim);

      final ClayAccents lightAccents = AppTheme.light.extension<ClayAccents>()!;
      final ClayAccents darkAccents = AppTheme.dark.extension<ClayAccents>()!;
      expect(lightAccents.water.tint, ClayAccents.light.water.tint);
      expect(
        lightAccents.lerp(darkAccents, 1).water.ink,
        darkAccents.water.ink,
      );
      expect(
        lightAccents.copyWith(note: darkAccents.note).note,
        darkAccents.note,
      );
    });
  });

  group('contrast', () {
    for (final (String name, AppColors c) in <(String, AppColors)>[
      ('dark', AppColors.dark),
      ('light', AppColors.light),
    ]) {
      test('$name theme text pairs are ≥ 4.5:1', () {
        final List<(String, Color, Color)> pairs = <(String, Color, Color)>[
          ('text on background', c.text, c.background),
          ('text on surface', c.text, c.surface),
          ('text on surface2', c.text, c.surface2),
          ('muted on background', c.muted, c.background),
          ('muted on surface', c.muted, c.surface),
          ('muted on surface2', c.muted, c.surface2),
          ('onPrimary on primary', c.onPrimary, c.primary),
          ('ok on surface', c.ok, c.surface),
          ('warn on surface', c.warn, c.surface),
          ('error on surface', c.error, c.surface),
          ('toast: background on text', c.background, c.text),
          ('primary on background', c.primary, c.background),
        ];
        for (final (label, fg, bg) in pairs) {
          final double ratio = _contrast(fg, bg);
          expect(
            ratio,
            greaterThanOrEqualTo(4.5),
            reason: '$label is ${ratio.toStringAsFixed(2)}:1',
          );
        }
      });
    }

    test('all text roles clear each surface layer', () {
      for (final AppColors c in <AppColors>[AppColors.light, AppColors.dark]) {
        final Map<String, Color> surfaces = <String, Color>{
          'background': c.background,
          'surface': c.surface,
          'surface2': c.surface2,
          'surfaceModal': c.surfaceModal,
        };
        final Map<String, Color> textRoles = <String, Color>{
          'text': c.text,
          'muted': c.muted,
          'primary': c.primary,
          'ok': c.ok,
          'warn': c.warn,
          'error': c.error,
          'ai': c.ai,
        };
        for (final MapEntry<String, Color> role in textRoles.entries) {
          for (final MapEntry<String, Color> surface in surfaces.entries) {
            final double ratio = _contrast(role.value, surface.value);
            expect(
              ratio,
              greaterThanOrEqualTo(4.5),
              reason:
                  '${c.isDark ? 'dark' : 'light'} ${role.key} on ${surface.key} is ${ratio.toStringAsFixed(2)}:1',
            );
          }
        }
        for (final MapEntry<String, Color> surface in surfaces.entries) {
          final double ratio = _contrast(c.outlineStrong, surface.value);
          expect(
            ratio,
            greaterThanOrEqualTo(3),
            reason:
                '${c.isDark ? 'dark' : 'light'} outlineStrong on ${surface.key} is ${ratio.toStringAsFixed(2)}:1',
          );
        }
        expect(_contrast(c.onPrimary, c.primary), greaterThanOrEqualTo(4.5));
        expect(_contrast(c.onAiFill, c.aiFill), greaterThanOrEqualTo(4.5));
        for (final MapEntry<String, Color> role in <MapEntry<String, Color>>[
          MapEntry<String, Color>('ai', c.ai),
          MapEntry<String, Color>('text', c.text),
          MapEntry<String, Color>('muted', c.muted),
        ]) {
          final double ratio = _contrast(role.value, c.aiTint);
          expect(
            ratio,
            greaterThanOrEqualTo(4.5),
            reason:
                '${c.isDark ? 'dark' : 'light'} ${role.key} on aiTint is ${ratio.toStringAsFixed(2)}:1',
          );
        }
      }
    });

    test('clay accent ink, text and muted clear each accent tint', () {
      for (final ClayAccents accents in <ClayAccents>[
        ClayAccents.light,
        ClayAccents.dark,
      ]) {
        final AppColors colors = accents == ClayAccents.dark
            ? AppColors.dark
            : AppColors.light;
        for (final (String name, ClayAccent accent) in <(String, ClayAccent)>[
          ('water', accents.water),
          ('steps', accents.steps),
          ('movement', accents.movement),
          ('note', accents.note),
        ]) {
          for (final (String role, Color foreground) in <(String, Color)>[
            ('ink', accent.ink),
            ('text', colors.text),
            ('muted', colors.muted),
          ]) {
            final double ratio = _contrast(foreground, accent.tint);
            expect(
              ratio,
              greaterThanOrEqualTo(4.5),
              reason: '$name $role on tint is ${ratio.toStringAsFixed(2)}:1',
            );
          }
        }
      }
    });
  });

  testWidgets('dark clay surfaces stay flat and use only the raised rim', (
    tester,
  ) async {
    for (final ClayDepth depth in ClayDepth.values) {
      await tester.pumpWidget(
        testScreen(
          Scaffold(
            body: ClaySurface(depth: depth, child: const Text('Clay')),
          ),
          themeMode: ThemeMode.dark,
        ),
      );
      final BoxDecoration decoration =
          tester
                  .widget<DecoratedBox>(
                    find.descendant(
                      of: find.byType(ClaySurface),
                      matching: find.byType(DecoratedBox),
                    ),
                  )
                  .decoration
              as BoxDecoration;
      expect(decoration.boxShadow, isEmpty, reason: '$depth');
      expect(decoration.gradient, isNull, reason: '$depth');
      expect(
        decoration.border != null,
        depth == ClayDepth.raised,
        reason: '$depth rim',
      );
    }
  });

  group('hit targets', () {
    Future<Size> sizeOf(WidgetTester tester, Widget child) async {
      await tester.pumpWidget(
        testScreen(
          Scaffold(
            body: Center(child: UnconstrainedBox(child: child)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return tester.getSize(find.byWidget(child));
    }

    testWidgets('buttons and icon buttons are at least 48 dp tall', (
      tester,
    ) async {
      final List<Widget> targets = <Widget>[
        PrimaryButton(label: 'Try again', onPressed: () {}, expanded: false),
        GhostButton(label: 'Skip for now', onPressed: () {}, expanded: false),
        LinkButton(label: 'Remind me later', onPressed: () {}),
        AppIconButton(
          icon: LucideIcons.bell,
          label: 'Reminders',
          onPressed: () {},
        ),
        AppSwitch(value: true, onChanged: (_) {}, label: 'Dark appearance'),
      ];
      for (final Widget w in targets) {
        final Size size = await sizeOf(tester, w);
        expect(
          size.height,
          greaterThanOrEqualTo(AppSize.button),
          reason: '${w.runtimeType} height ${size.height}',
        );
        expect(
          size.width,
          greaterThanOrEqualTo(AppSize.button),
          reason: '${w.runtimeType} width ${size.width}',
        );
      }
    });

    testWidgets('chips are 34 dp, or 44 dp as a main control', (tester) async {
      final Size small = await sizeOf(
        tester,
        AppChip(label: 'Diabetes', onTap: () {}),
      );
      expect(small.height, greaterThanOrEqualTo(AppSize.button));
      expect(small.width, greaterThanOrEqualTo(AppSize.button));
      expect(
        tester
            .getSize(
              find
                  .descendant(
                    of: find.byType(AppChip),
                    matching: find.byType(ClaySurface),
                  )
                  .first,
            )
            .height,
        AppSize.chip,
      );
      final Size large = await sizeOf(
        tester,
        AppChip(label: '30 min', large: true, onTap: () {}),
      );
      expect(large.height, greaterThanOrEqualTo(AppSize.chipLarge));
      expect(
        tester
            .getSize(
              find
                  .descendant(
                    of: find.byType(AppChip),
                    matching: find.byType(ClaySurface),
                  )
                  .first,
            )
            .height,
        AppSize.chipLarge,
      );
    });

    testWidgets(
      'nav slots are full-height hit targets with a 64 × 32 indicator',
      (tester) async {
        await tester.pumpWidget(
          testScreen(
            Scaffold(
              body: Align(
                alignment: Alignment.bottomCenter,
                child: FloatingNav(
                  items: const <NavItem>[
                    NavItem(icon: LucideIcons.home, label: 'Home'),
                    NavItem(icon: LucideIcons.fileText, label: 'Reports'),
                  ],
                  selectedIndex: 0,
                  onSelected: (_) {},
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final Size slot = tester.getSize(
          find.ancestor(of: find.text('Home'), matching: find.byType(InkWell)),
        );
        expect(slot.height, AppSize.navHeight);
        expect(slot.width, greaterThanOrEqualTo(AppSize.navItemWidth));
        final Size indicator = tester.getSize(
          find.descendant(
            of: find.ancestor(
              of: find.text('Home'),
              matching: find.byType(InkWell),
            ),
            matching: find.byType(AnimatedContainer),
          ),
        );
        expect(indicator.width, AppSize.navIndicatorWidth);
        expect(indicator.height, AppSize.navIndicatorHeight);
      },
    );

    testWidgets('five nav slots fit a 320 dp screen at 200 % text', (
      tester,
    ) async {
      await usePhone(tester, size: const Size(320, 640));
      await tester.pumpWidget(
        testScreen(
          Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: FloatingNav(
                items: const <NavItem>[
                  NavItem(icon: LucideIcons.home, label: 'Home'),
                  NavItem(icon: LucideIcons.fileText, label: 'Reports'),
                  NavItem(icon: LucideIcons.pill, label: 'Meds'),
                  NavItem(icon: LucideIcons.heart, label: 'Wellness'),
                  NavItem(icon: LucideIcons.menu, label: 'More'),
                ],
                selectedIndex: 3,
                onSelected: (_) {},
              ),
            ),
          ),
          size: const Size(320, 640),
          textScale: 2.0,
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final Finder slot = find.ancestor(
        of: find.text('Wellness'),
        matching: find.byType(InkWell),
      );
      // 320 − 2·14 inset − 2·6 padding = 280 → 56 per slot, as in the mockup.
      expect(tester.getSize(slot).width, AppSize.navItemWidth);
      final Size indicator = tester.getSize(
        find.descendant(of: slot, matching: find.byType(AnimatedContainer)),
      );
      expect(
        indicator.width,
        AppSize.navItemWidth - 2 * AppSize.navIndicatorGap,
      );
    });

    testWidgets('nav uses tone and a rim without dark shadows or gradients', (
      tester,
    ) async {
      await tester.pumpWidget(
        testScreen(
          Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: FloatingNav(
                items: const <NavItem>[
                  NavItem(icon: LucideIcons.home, label: 'Home'),
                  NavItem(icon: LucideIcons.fileText, label: 'Reports'),
                  NavItem(icon: LucideIcons.heart, label: 'Wellness'),
                  NavItem(icon: LucideIcons.menu, label: 'More'),
                ],
                selectedIndex: 0,
                onSelected: (_) {},
              ),
            ),
          ),
          themeMode: ThemeMode.dark,
        ),
      );
      await tester.pumpAndSettle();
      final context = tester.element(find.text('Home'));
      final colors = Theme.of(context).extension<AppColors>()!;
      final Finder navSurface = find
          .descendant(
            of: find.byType(FloatingNav),
            matching: find.byType(ClaySurface),
          )
          .first;
      final decoration =
          tester
                  .widget<DecoratedBox>(
                    find
                        .descendant(
                          of: navSurface,
                          matching: find.byType(DecoratedBox),
                        )
                        .first,
                  )
                  .decoration
              as BoxDecoration;
      expect(decoration.color, colors.surface2);
      expect(decoration.boxShadow, isEmpty);
      expect(decoration.gradient, isNull);
      expect(decoration.border, isNotNull);
    });

    testWidgets('light nav uses its raised clay treatment', (tester) async {
      await tester.pumpWidget(
        testScreen(
          Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: FloatingNav(
                items: const <NavItem>[
                  NavItem(icon: LucideIcons.home, label: 'Home'),
                  NavItem(icon: LucideIcons.fileText, label: 'Reports'),
                  NavItem(icon: LucideIcons.heart, label: 'Wellness'),
                  NavItem(icon: LucideIcons.menu, label: 'More'),
                ],
                selectedIndex: 0,
                onSelected: (_) {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final colors = Theme.of(
        tester.element(find.text('Home')),
      ).extension<AppColors>()!;
      final Finder navSurface = find
          .descendant(
            of: find.byType(FloatingNav),
            matching: find.byType(ClaySurface),
          )
          .first;
      final decoration =
          tester
                  .widget<DecoratedBox>(
                    find
                        .descendant(
                          of: navSurface,
                          matching: find.byType(DecoratedBox),
                        )
                        .first,
                  )
                  .decoration
              as BoxDecoration;
      expect(decoration.color, colors.surface2);
      expect(decoration.boxShadow, isNotEmpty);
      expect(decoration.gradient, isNotNull);
    });
  });

  testWidgets('upload progress fill grows from the leading edge', (
    tester,
  ) async {
    await tester.pumpWidget(
      testScreen(
        const Scaffold(
          body: Center(
            child: SizedBox(width: 200, child: ProgressBar(value: 0.25)),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final Finder bar = find.byType(ProgressBar);
    final Rect track = tester.getRect(
      find.descendant(of: bar, matching: find.byType(ClipRRect)),
    );
    final Rect fill = tester.getRect(
      find.descendant(of: bar, matching: find.byType(AnimatedContainer)),
    );
    expect(fill.left, closeTo(track.left, 0.1));
    expect(fill.width, closeTo(track.width * 0.25, 0.1));
  });

  testWidgets('AI busy action glows only in dark mode while busy', (
    tester,
  ) async {
    for (final ThemeMode mode in <ThemeMode>[ThemeMode.light, ThemeMode.dark]) {
      await tester.pumpWidget(
        testScreen(
          const AiBusyAction(
            busy: true,
            child: SizedBox(width: 120, height: 48),
          ),
          themeMode: mode,
        ),
      );
      await tester.pumpAndSettle();
      final DecoratedBox box = tester.widget<DecoratedBox>(
        find.descendant(
          of: find.byType(AiBusyAction),
          matching: find.byType(DecoratedBox),
        ),
      );
      final shadows = (box.decoration as BoxDecoration).boxShadow;
      expect(shadows, mode == ThemeMode.dark ? hasLength(1) : isEmpty);
    }
  });

  group('source integrity', () {
    final Directory lib = Directory('lib');
    final List<File> files = lib
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .toList();

    String rel(File f) => f.path.replaceAll('\\', '/');

    test('no BackdropFilter or blur anywhere in lib/', () {
      for (final File f in files) {
        final String src = f.readAsStringSync();
        expect(src, isNot(contains('BackdropFilter')), reason: rel(f));
        expect(src, isNot(contains('ImageFilter.blur')), reason: rel(f));
      }
    });

    test('shadows stay in approved theme files', () {
      for (final File f in files) {
        if (rel(f).endsWith('theme/app_tokens.dart') ||
            rel(f).endsWith('theme/ai_surface.dart') ||
            rel(f).endsWith('theme/clay_tokens.dart') ||
            rel(f).endsWith('theme/clay_surface.dart')) {
          continue;
        }
        expect(
          f.readAsStringSync(),
          isNot(contains('BoxShadow(')),
          reason: rel(f),
        );
      }
    });

    test('gradients stay in the shimmer and clay surface files', () {
      for (final File f in files) {
        if (rel(f).endsWith('core/widgets/feedback_loading.dart') ||
            rel(f).endsWith('core/router.dart') ||
            rel(f).endsWith('theme/clay_surface.dart')) {
          continue;
        }
        final String src = f.readAsStringSync();
        expect(src, isNot(contains('LinearGradient(')), reason: rel(f));
        expect(src, isNot(contains('RadialGradient(')), reason: rel(f));
        expect(src, isNot(contains('SweepGradient(')), reason: rel(f));
      }
    });

    test('native splash and icon generator stay flat', () {
      final File generator = File('../tool/generate_icons.py');
      expect(generator.existsSync(), isTrue, reason: 'run tests from app/');
      final String gen = generator.readAsStringSync();
      expect(gen, isNot(contains('GRADIENT')));
      expect(gen, isNot(contains('sample_gradient')));
      expect(gen, isNot(contains('LinearGradient')));
      expect(gen, isNot(contains('add_specular')));
      expect(gen, contains('#182346'));
      expect(gen, contains('#0E0D15'));
      expect(gen, contains('#F7F4F2'));

      for (final String path in <String>[
        'android/app/src/main/res/drawable/launch_background.xml',
        'android/app/src/main/res/drawable-v21/launch_background.xml',
        'android/app/src/main/res/values/colors.xml',
        'android/app/src/main/res/values-night/colors.xml',
      ]) {
        final String src = File(path).readAsStringSync();
        // Strip XML comments before checking to avoid false positives
        final String srcNoComments = src.replaceAll(
          RegExp(r'<!--.*?-->', dotAll: true),
          '',
        );
        expect(
          srcNoComments.toLowerCase(),
          isNot(contains('gradient')),
          reason: path,
        );
      }
      expect(
        File('android/app/src/main/res/values/colors.xml').readAsStringSync(),
        contains('#F7F4F2'),
      );
      expect(
        File(
          'android/app/src/main/res/values-night/colors.xml',
        ).readAsStringSync(),
        contains('#0E0D15'),
      );
    });

    test('no hex colour literals outside the theme token files', () {
      final RegExp hex = RegExp(r'Color\(0x[0-9A-Fa-f]{6,8}\)');
      for (final File f in files) {
        if (rel(f).endsWith('theme/app_colors.dart') ||
            rel(f).endsWith('theme/app_tokens.dart') ||
            rel(f).endsWith('theme/clay_tokens.dart')) {
          continue;
        }
        expect(
          hex.hasMatch(f.readAsStringSync()),
          isFalse,
          reason: '${rel(f)} contains a hex colour literal',
        );
      }
    });

    test('no Colors.<name> swatches outside the theme', () {
      final RegExp swatch = RegExp(r'Colors\.(?!transparent)[a-z]+');
      for (final File f in files) {
        if (rel(f).contains('/theme/')) continue;
        expect(
          swatch.hasMatch(f.readAsStringSync()),
          isFalse,
          reason: '${rel(f)} uses a Material swatch instead of a token',
        );
      }
    });
  });
}
