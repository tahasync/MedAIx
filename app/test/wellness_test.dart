import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tahasync_medaix/core/widgets/widgets.dart';
import 'package:tahasync_medaix/data/fake/fake_repositories.dart';
import 'package:tahasync_medaix/features/wellness/data/wellness_goal_celebration_store.dart';
import 'package:tahasync_medaix/features/wellness/data/wellness_repository.dart';
import 'package:tahasync_medaix/features/wellness/ui/wellness_content.dart';
import 'package:tahasync_medaix/features/wellness/ui/wellness_screen.dart';
import 'package:tahasync_medaix/theme/app_theme.dart';
import 'package:tahasync_medaix/theme/clay_surface.dart';

import 'support/test_app.dart';

Widget wellnessScreen({
  double textScale = 1,
  WellnessDay? seed,
  Size size = const Size(390, 844),
  ThemeMode themeMode = ThemeMode.light,
  FakeWellnessRepository? repository,
  WellnessGoalCelebrationStore? celebrationStore,
  AppHaptics? haptics,
  bool disableAnimations = false,
}) => testScreen(
  const WellnessScreen(),
  size: size,
  textScale: textScale,
  themeMode: themeMode,
  disableAnimations: disableAnimations,
  overrides: [
    ...fakeOverrides(
      wellness:
          repository ??
          FakeWellnessRepository(
            latency: Duration.zero,
            seed: seed,
            clock: () => DateTime(2026, 11, 30),
          ),
    ),
    wellnessGoalCelebrationStoreProvider.overrideWithValue(
      celebrationStore ?? _RecordingGoalCelebrationStore(),
    ),
    if (haptics != null) appHapticsProvider.overrideWithValue(haptics),
  ],
);

Future<void> _openWaterSheet(WidgetTester tester) async {
  final Finder action = find.bySemanticsLabel('Add a custom amount of water');
  await tester.ensureVisible(action);
  await tester.tap(action);
  await tester.pumpAndSettle();
}

Future<void> _openStepsSheet(WidgetTester tester) async {
  final Finder action = find.bySemanticsLabel('Add a custom number of steps');
  await tester.ensureVisible(action);
  await tester.tap(action);
  await tester.pumpAndSettle();
}

Future<void> _openMovementSheet(WidgetTester tester) async {
  final Finder action = find.bySemanticsLabel('Log another activity');
  await tester.ensureVisible(action);
  await tester.tap(action);
  await tester.pumpAndSettle();
}

class _RecordingWellnessRepository extends FakeWellnessRepository {
  _RecordingWellnessRepository()
    : super(latency: Duration.zero, seed: _baseDay);

  final List<String> calls = <String>[];

  @override
  Future<WellnessDay> addWater(int ml) {
    calls.add('water:$ml');
    return super.addWater(ml);
  }

  @override
  Future<WellnessDay> addSteps(int steps) {
    calls.add('steps:$steps');
    return super.addSteps(steps);
  }

  @override
  Future<WellnessDay> logExercise(String label, {int minutes = 10}) {
    calls.add('movement:$label:$minutes');
    return super.logExercise(label, minutes: minutes);
  }

  @override
  Future<WellnessDay> saveCheckIn(int score, {String? note}) {
    calls.add('checkin:$score:${note == null ? 'none' : 'with-note'}');
    return super.saveCheckIn(score, note: note);
  }
}

class _WeekRepository extends FakeWellnessRepository {
  _WeekRepository(this.days)
    : super(
        latency: Duration.zero,
        seed: _baseDay,
        clock: () => DateTime(2026, 11, 30),
      );

  final List<WellnessDay> days;

  @override
  Future<List<WellnessDay>> week({DateTime? end}) async => days;
}

List<WellnessDay> _weekWithLoggedDays(int loggedCount) => <WellnessDay>[
  for (int index = 0; index < 7; index++)
    WellnessDay(
      waterMl: index < loggedCount ? 250 : 0,
      waterGoalMl: 2400,
      steps: 0,
      stepGoal: 6000,
      exerciseLabel: null,
      stepGoalNote: 'general starting goal',
      date: DateTime.utc(
        2026,
        11,
        24 + index,
      ).toIso8601String().substring(0, 10),
    ),
];

const WellnessDay _baseDay = WellnessDay(
  waterMl: 750,
  waterGoalMl: 2400,
  steps: 4120,
  stepGoal: 6000,
  exerciseLabel: null,
  stepGoalNote: 'goal set for your condition',
  date: '2026-11-30',
);

class _RecordingGoalCelebrationStore implements WellnessGoalCelebrationStore {
  final Map<String, Set<String>> _values = <String, Set<String>>{};

  @override
  Future<Set<String>> markNewlyReached({
    required String userId,
    required String day,
    required Set<String> reached,
  }) async {
    final String key = '$userId:$day';
    final Set<String> previous = _values.putIfAbsent(key, () => <String>{});
    final Set<String> added = reached.difference(previous);
    previous.addAll(reached);
    return added;
  }
}

class _RecordingHaptics extends AppHaptics {
  int taps = 0;
  int successes = 0;
  int errors = 0;
  int selects = 0;

  @override
  void tap() => taps++;

  @override
  void success() => successes++;

  @override
  void error() => errors++;

  @override
  void select() => selects++;
}

void main() {
  test('sleep formatting covers zero, minutes and a full day', () {
    expect(formatSleep(0), '0 min');
    expect(formatSleep(59), '59 min');
    expect(formatSleep(1440), '24 h');
  });

  testWidgets('hero score ring exposes its value to assistive technology', (
    tester,
  ) async {
    await usePhone(tester);
    await tester.pumpWidget(wellnessScreen());
    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel('Habit score, 40 percent'), findsOneWidget);
  });

  testWidgets('water tile exposes both quick-add amounts', (tester) async {
    await usePhone(tester);
    await tester.pumpWidget(wellnessScreen());
    await tester.pumpAndSettle();

    expect(
      find.bySemanticsLabel('Add 250 millilitres of water'),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel('Add 500 millilitres of water'),
      findsOneWidget,
    );
  });

  test('formatThousands adds separators', () {
    expect(formatThousands(0), '0');
    expect(formatThousands(999), '999');
    expect(formatThousands(4120), '4,120');
    expect(formatThousands(1234567), '1,234,567');
  });

  testWidgets('shows the daily log, progress and practical habit cards', (
    tester,
  ) async {
    await usePhone(tester);
    await tester.pumpWidget(wellnessScreen());
    await tester.pumpAndSettle();

    expect(find.text('Wellness'), findsOneWidget);
    expect(find.text('Your daily log'), findsOneWidget);
    expect(find.text('Today’s progress'), findsNothing);
    expect(find.text('40%'), findsOneWidget);
    expect(
      find.text('Based on habits you log here; it is not a health assessment.'),
      findsOneWidget,
    );
    expect(find.text('Water'), findsOneWidget);
    expect(find.text('750'), findsOneWidget);
    expect(find.text('of 2,400 ml'), findsOneWidget);
    expect(find.text('Steps'), findsOneWidget);
    expect(find.text('of 6,000 steps'), findsOneWidget);
    expect(find.text('Movement'), findsOneWidget);
    expect(find.text('No activity logged today'), findsOneWidget);
    expect(find.byType(ProgressBar), findsNWidgets(2));
  });

  testWidgets('habit cards use compact padding', (tester) async {
    await usePhone(tester);
    await tester.pumpWidget(wellnessScreen());
    await tester.pumpAndSettle();

    final List<BentoTile> tiles = tester
        .widgetList<BentoTile>(find.byType(BentoTile))
        .take(3)
        .toList();
    expect(tiles, hasLength(3));
    expect(
      tiles.map((tile) => tile.padding),
      everyElement(const EdgeInsets.all(AppSpace.lg)),
    );
    final Finder waterTile = find.ancestor(
      of: find.text('750'),
      matching: find.byType(BentoTile),
    );
    expect(tester.getSize(waterTile).height, lessThan(320));
    final Finder stepsTile = find.ancestor(
      of: find.text('4,120'),
      matching: find.byType(BentoTile),
    );
    final List<Finder> habitTiles = <Finder>[
      waterTile,
      stepsTile,
      find.ancestor(
        of: find.text('No activity logged today'),
        matching: find.byType(BentoTile),
      ),
    ];
    for (final Finder tile in habitTiles) {
      final List<AppChip> chips = tester
          .widgetList<AppChip>(
            find.descendant(of: tile, matching: find.byType(AppChip)),
          )
          .toList();
      final List<double> actionWidths = chips
          .map((AppChip chip) => tester.getSize(find.byWidget(chip)).width)
          .toList();
      expect(actionWidths, isNotEmpty);
      expect(
        actionWidths,
        everyElement(greaterThanOrEqualTo(AppSize.buttonSmall)),
      );
      final Finder firstChip = find
          .descendant(of: tile, matching: find.byType(AppChip))
          .first;
      final Finder surface = find.descendant(
        of: firstChip,
        matching: find.byType(ClaySurface),
      );
      expect(
        tester.getSize(surface).width,
        greaterThanOrEqualTo(AppSize.buttonSmall),
      );
    }
    expect(
      tester
          .getSize(find.bySemanticsLabel('Add 250 millilitres of water'))
          .height,
      greaterThanOrEqualTo(AppSize.buttonSmall),
    );
    final Finder movementTile = habitTiles.last;
    expect(tester.widget<BentoTile>(movementTile).span, 2);
    expect(tester.getSize(movementTile).height, lessThan(260));
  });

  testWidgets('week strip reports logged days and opens a read-only day', (
    tester,
  ) async {
    await usePhone(tester);
    await tester.pumpWidget(wellnessScreen());
    await tester.pumpAndSettle();

    expect(find.text('1 of 7 days logged this week'), findsOneWidget);
    expect(find.text('Tue'), findsOneWidget);
    expect(find.text('Wed'), findsOneWidget);
    expect(find.text('Thu'), findsOneWidget);
    final Finder monday = find.bySemanticsLabel(
      RegExp(r'Monday, (selected, )?40 percent'),
    );
    expect(monday, findsOneWidget);
    await tester.tap(monday);
    await tester.pumpAndSettle();

    expect(find.text('Monday'), findsOneWidget);
    expect(find.text('750 ml'), findsOneWidget);
    expect(find.widgetWithText(PrimaryButton, 'Add'), findsNothing);
  });

  testWidgets(
    'week strip keeps the latest day at the right when input is reversed',
    (tester) async {
      await usePhone(tester);
      final List<WellnessDay> reversedDays = _weekWithLoggedDays(
        0,
      ).reversed.toList();
      await tester.pumpWidget(
        wellnessScreen(repository: _WeekRepository(reversedDays)),
      );
      await tester.pumpAndSettle();

      expect(
        tester.getCenter(find.text('Mon')).dx,
        greaterThan(tester.getCenter(find.text('Sun')).dx),
      );
      expect(
        find.bySemanticsLabel(RegExp(r'Monday, (selected, )?0 percent')),
        findsOneWidget,
      );
    },
  );

  testWidgets('week strip marks a completed daily ring', (tester) async {
    await usePhone(tester);
    final List<WellnessDay> days = _weekWithLoggedDays(0);
    days[6] = const WellnessDay(
      waterMl: 2400,
      waterGoalMl: 2400,
      steps: 6000,
      stepGoal: 6000,
      exerciseLabel: 'Walk',
      stepGoalNote: 'general starting goal',
      date: '2026-11-30',
    );
    await tester.pumpWidget(wellnessScreen(repository: _WeekRepository(days)));
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
    expect(
      find.bySemanticsLabel(
        RegExp(r'Monday, (selected, )?100 percent, goal reached'),
      ),
      findsOneWidget,
    );
    final Finder dayButton = find.ancestor(
      of: find.text('Mon'),
      matching: find.byType(InkWell),
    );
    final Rect ring = tester.getRect(
      find.descendant(of: dayButton, matching: find.byType(CustomPaint)).first,
    );
    final Rect check = tester.getRect(find.byIcon(Icons.check_rounded));
    expect(check.center.dx, lessThanOrEqualTo(ring.right + 1));
    expect(check.center.dx, greaterThanOrEqualTo(ring.left));
  });

  for (final int loggedCount in <int>[0, 3, 7]) {
    testWidgets('week strip counts $loggedCount logged days', (tester) async {
      await usePhone(tester);
      await tester.pumpWidget(
        wellnessScreen(
          repository: _WeekRepository(_weekWithLoggedDays(loggedCount)),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('$loggedCount of 7 days logged this week'),
        findsOneWidget,
      );
    });
  }

  testWidgets('week day semantics include weekday and score', (tester) async {
    await usePhone(tester);
    final List<WellnessDay> days = _weekWithLoggedDays(0);
    days[2] = const WellnessDay(
      waterMl: 2100,
      waterGoalMl: 2100,
      steps: 3750,
      stepGoal: 6000,
      exerciseLabel: null,
      stepGoalNote: 'general starting goal',
      date: '2026-11-26',
    );
    await tester.pumpWidget(wellnessScreen(repository: _WeekRepository(days)));
    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel('Thursday, 65 percent'), findsOneWidget);
  });

  testWidgets('week strip remains horizontally scrollable at large text', (
    tester,
  ) async {
    await usePhone(tester, size: const Size(320, 844));
    await tester.pumpWidget(
      wellnessScreen(
        textScale: 2,
        size: const Size(320, 844),
        repository: _WeekRepository(_weekWithLoggedDays(3)),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    final Finder caption = find.text('3 of 7 days logged this week');
    await tester.scrollUntilVisible(caption, 160);
    await tester.pumpAndSettle();
    expect(
      tester
          .widgetList<SingleChildScrollView>(find.byType(SingleChildScrollView))
          .any((scroll) => scroll.scrollDirection == Axis.horizontal),
      isTrue,
    );
  });

  testWidgets('custom water submit stays reachable above floating navigation', (
    tester,
  ) async {
    await usePhone(tester);
    await tester.pumpWidget(testAppAt('/wellness'));
    await tester.pumpAndSettle();

    final Finder action = find.bySemanticsLabel('Add a custom amount of water');
    await tester.ensureVisible(action);
    await tester.tap(action);
    await tester.pumpAndSettle();
    final Finder input = find.byKey(
      const ValueKey<String>('wellness-water-input'),
    );
    await tester.enterText(input, '500');
    await tester.pumpAndSettle();

    final Finder add = find.widgetWithText(PrimaryButton, 'Add');
    expect(add.hitTestable(), findsOneWidget);
    await tester.tap(add);
    await tester.pumpAndSettle();

    expect(find.text('1,250'), findsOneWidget);
    expect(find.text('Added 500 ml of water'), findsOneWidget);
  });

  testWidgets('custom steps submit stays reachable above floating navigation', (
    tester,
  ) async {
    await usePhone(tester);
    await tester.pumpWidget(testAppAt('/wellness'));
    await tester.pumpAndSettle();

    final Finder action = find.bySemanticsLabel('Add a custom number of steps');
    await tester.ensureVisible(action);
    await tester.tap(action);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey<String>('wellness-steps-input')),
      '1200',
    );
    await tester.pumpAndSettle();

    final Finder add = find.widgetWithText(PrimaryButton, 'Add');
    expect(add.hitTestable(), findsOneWidget);
    await tester.tap(add);
    await tester.pumpAndSettle();

    expect(find.text('5,320'), findsOneWidget);
    expect(find.text('Added 1,200 steps'), findsOneWidget);
  });

  testWidgets('+250 ml updates the text and toasts', (tester) async {
    await usePhone(tester);
    await tester.pumpWidget(wellnessScreen());
    await tester.pumpAndSettle();

    await tester.tap(find.bySemanticsLabel('Add 250 millilitres of water'));
    await tester.pumpAndSettle();

    expect(find.text('1,000'), findsOneWidget);
    expect(find.text('of 2,400 ml'), findsOneWidget);
    expect(find.text('Added 250 ml of water'), findsOneWidget);
  });

  testWidgets('undo restores the prior total and gives one select haptic', (
    tester,
  ) async {
    await usePhone(tester);
    final _RecordingHaptics haptics = _RecordingHaptics();
    await tester.pumpWidget(wellnessScreen(haptics: haptics));
    await tester.pumpAndSettle();

    await tester.tap(find.bySemanticsLabel('Add 250 millilitres of water'));
    await tester.pumpAndSettle();
    expect(find.text('1,000'), findsOneWidget);
    expect(find.text('Undo'), findsOneWidget);
    expect(
      tester.widget<SnackBar>(find.byType(SnackBar)).duration,
      const Duration(seconds: 5),
    );

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();

    expect(find.text('750'), findsOneWidget);
    expect(haptics.selects, 1);
  });

  testWidgets('movement entries record the entered activity and minutes', (
    tester,
  ) async {
    await usePhone(tester, size: const Size(390, 1200));
    await tester.pumpWidget(wellnessScreen());
    await tester.pumpAndSettle();

    await _openMovementSheet(tester);

    await tester.enterText(
      find.byKey(const ValueKey<String>('wellness-movement-activity')),
      'Stretching',
    );
    await tester.enterText(
      find.byKey(const ValueKey<String>('wellness-movement-minutes')),
      '20',
    );
    await tester.tap(find.widgetWithText(PrimaryButton, 'Add'));
    await tester.pumpAndSettle();

    expect(find.text('Stretching · 20 min today'), findsOneWidget);
    expect(find.text('Other activity'), findsWidgets);
    expect(find.text('Stretching logged'), findsOneWidget);

    await _openMovementSheet(tester);
    await tester.enterText(
      find.byKey(const ValueKey<String>('wellness-movement-activity')),
      'Stretching',
    );
    await tester.enterText(
      find.byKey(const ValueKey<String>('wellness-movement-minutes')),
      '15',
    );
    await tester.tap(find.widgetWithText(PrimaryButton, 'Add'));
    await tester.pumpAndSettle();
    expect(find.text('Stretching · 35 min today'), findsOneWidget);
  });

  testWidgets('movement duration presets have equal non-overlapping widths', (
    tester,
  ) async {
    await usePhone(tester, size: const Size(390, 1200));
    await tester.pumpWidget(
      wellnessScreen(size: const Size(390, 1200), textScale: 1.5),
    );
    await tester.pumpAndSettle();
    final Finder movementAction = find.bySemanticsLabel('Log another activity');
    await tester.drag(find.byType(ListView).first, const Offset(0, -900));
    await tester.pumpAndSettle();
    await tester.tap(movementAction.first);
    await tester.pumpAndSettle();

    final List<double> widths = <double>[
      for (final String label in ['10 min', '20 min', '30 min'])
        tester
            .getSize(
              find.ancestor(
                of: find.text(label),
                matching: find.byType(AppChip),
              ),
            )
            .width,
    ];
    expect(widths[0], greaterThanOrEqualTo(48));
    expect(widths[1], widths[0]);
    expect(widths[2], widths[0]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('logs a validated step entry', (tester) async {
    await usePhone(tester);
    await tester.pumpWidget(wellnessScreen());
    await tester.pumpAndSettle();

    await tester.tap(find.bySemanticsLabel('Add a custom number of steps'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey<String>('wellness-steps-input')),
      '1200',
    );
    await tester.tap(find.widgetWithText(PrimaryButton, 'Add'));
    await tester.pumpAndSettle();

    expect(find.text('5,320'), findsOneWidget);
    expect(find.text('of 6,000 steps'), findsOneWidget);
    expect(find.text('Added 1,200 steps'), findsOneWidget);
  });

  testWidgets('respects a clinician-set fluid limit without an estimate', (
    tester,
  ) async {
    await usePhone(tester);
    await tester.pumpWidget(
      wellnessScreen(
        seed: const WellnessDay(
          waterMl: 500,
          waterGoalMl: null,
          steps: 1000,
          stepGoal: 4000,
          exerciseLabel: null,
          stepGoalNote: 'A lower starting goal based on your saved condition.',
          waterGoalNote:
              'Follow your clinician’s fluid limit; no estimate is shown.',
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('500'), findsOneWidget);
    expect(find.text('ml logged today'), findsOneWidget);
    expect(find.text('Your care plan sets a fluid limit.'), findsOneWidget);
    expect(find.byType(ProgressBar), findsOneWidget);
  });

  testWidgets('zero state invites logging without showing zero percent', (
    tester,
  ) async {
    await usePhone(tester);
    await tester.pumpWidget(
      wellnessScreen(
        seed: const WellnessDay(
          waterMl: 0,
          waterGoalMl: 2400,
          steps: 0,
          stepGoal: 6000,
          exerciseLabel: null,
          stepGoalNote: 'Starting goal.',
          date: '2026-11-30',
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Start your day'), findsOneWidget);
    expect(find.text('Start with a glass of water.'), findsOneWidget);
    expect(find.text('0%'), findsNothing);
    expect(
      find.bySemanticsLabel('Habit score, start your day'),
      findsOneWidget,
    );
  });

  testWidgets('pending entries show a local-save caption on each habit', (
    tester,
  ) async {
    await usePhone(tester);
    await tester.pumpWidget(
      wellnessScreen(
        seed: _baseDay.copyWith(pendingSyncCount: 2, isOffline: true),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Saved on this device'), findsNWidgets(3));
  });

  testWidgets('goal-reached haptics are persisted across screen rebuilds', (
    tester,
  ) async {
    const WellnessDay completed = WellnessDay(
      waterMl: 2400,
      waterGoalMl: 2400,
      steps: 6000,
      stepGoal: 6000,
      exerciseLabel: 'Walk',
      exerciseMinutes: 10,
      stepGoalNote: 'Starting goal.',
      date: '2026-11-30',
    );
    final _RecordingGoalCelebrationStore store =
        _RecordingGoalCelebrationStore();
    final _RecordingHaptics haptics = _RecordingHaptics();
    await usePhone(tester);

    await tester.pumpWidget(
      wellnessScreen(
        seed: completed,
        celebrationStore: store,
        haptics: haptics,
      ),
    );
    await tester.pumpAndSettle();
    await tester.pump();

    expect(find.text('Goal reached'), findsNWidgets(3));
    expect(haptics.successes, 3);

    await tester.pumpWidget(
      wellnessScreen(
        seed: completed,
        celebrationStore: store,
        haptics: haptics,
      ),
    );
    await tester.pumpAndSettle();
    await tester.pump();
    expect(haptics.successes, 3);
  });

  for (final theme in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('wellness actions remain legible at large text in $theme', (
      tester,
    ) async {
      const size = Size(320, 844);
      await usePhone(tester, size: size);
      await tester.pumpWidget(
        wellnessScreen(size: size, textScale: 2, themeMode: theme),
      );
      await tester.pumpAndSettle();

      expect(find.text('+250 ml water'), findsWidgets);
      await tester.scrollUntilVisible(
        find.text('Walk · 10 min'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Stretch · 10 min'), findsOneWidget);
      expect(find.text('Other activity'), findsOneWidget);
      for (final label in [
        'Log a 10 minute walk',
        'Log 10 minutes of stretching',
        'Log another activity',
      ]) {
        final action = find.bySemanticsLabel(label);
        await tester.ensureVisible(action);
        expect(tester.getSize(action).height, greaterThanOrEqualTo(48));
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('preset quick actions call the repository with exact values', (
    tester,
  ) async {
    final _RecordingWellnessRepository repository =
        _RecordingWellnessRepository();
    await usePhone(tester, size: const Size(390, 1200));
    await tester.pumpWidget(wellnessScreen(repository: repository));
    await tester.pumpAndSettle();

    for (final String label in [
      'Add 250 millilitres of water',
      'Add 500 millilitres of water',
      'Add 1,000 steps',
      'Add 500 steps',
      'Log a 10 minute walk',
      'Log 10 minutes of stretching',
    ]) {
      final Finder action = find.bySemanticsLabel(label);
      await tester.ensureVisible(action);
      await tester.tap(action);
      await tester.pumpAndSettle();
    }

    expect(repository.calls, [
      'water:250',
      'water:500',
      'steps:1000',
      'steps:500',
      'movement:Walk:10',
      'movement:Stretch:10',
    ]);
  });

  testWidgets('water sheet validates zero, text and range edges', (
    tester,
  ) async {
    final _RecordingWellnessRepository repository =
        _RecordingWellnessRepository();
    await usePhone(tester, size: const Size(390, 1200));
    await tester.pumpWidget(wellnessScreen(repository: repository));
    await tester.pumpAndSettle();
    await _openWaterSheet(tester);

    for (final String value in ['0', '2001', 'text']) {
      await tester.enterText(
        find.byKey(const ValueKey<String>('wellness-water-input')),
        value,
      );
      await tester.tap(find.widgetWithText(PrimaryButton, 'Add'));
      await tester.pumpAndSettle();
      expect(find.text('Enter 1 to 2,000 ml'), findsOneWidget);
    }
    for (final String value in ['1', '2000']) {
      if (value == '2000') await _openWaterSheet(tester);
      await tester.enterText(
        find.byKey(const ValueKey<String>('wellness-water-input')),
        value,
      );
      await tester.tap(find.widgetWithText(PrimaryButton, 'Add'));
      await tester.pumpAndSettle();
    }
    expect(repository.calls, ['water:1', 'water:2000']);
  });

  testWidgets('steps sheet validates zero, text and range edges', (
    tester,
  ) async {
    final _RecordingWellnessRepository repository =
        _RecordingWellnessRepository();
    await usePhone(tester, size: const Size(390, 1200));
    await tester.pumpWidget(wellnessScreen(repository: repository));
    await tester.pumpAndSettle();
    await _openStepsSheet(tester);

    for (final String value in ['0', '50001', 'text']) {
      await tester.enterText(
        find.byKey(const ValueKey<String>('wellness-steps-input')),
        value,
      );
      await tester.tap(find.widgetWithText(PrimaryButton, 'Add'));
      await tester.pumpAndSettle();
      expect(find.text('Enter 1 to 50,000 steps'), findsOneWidget);
    }
    for (final String value in ['1', '50000']) {
      if (value == '50000') await _openStepsSheet(tester);
      await tester.enterText(
        find.byKey(const ValueKey<String>('wellness-steps-input')),
        value,
      );
      await tester.tap(find.widgetWithText(PrimaryButton, 'Add'));
      await tester.pumpAndSettle();
    }
    expect(repository.calls, ['steps:1', 'steps:50000']);
  });

  testWidgets('movement sheet validates custom duration bounds', (
    tester,
  ) async {
    final _RecordingWellnessRepository repository =
        _RecordingWellnessRepository();
    await usePhone(tester, size: const Size(390, 1200));
    await tester.pumpWidget(wellnessScreen(repository: repository));
    await tester.pumpAndSettle();
    await _openMovementSheet(tester);
    await tester.enterText(
      find.byKey(const ValueKey<String>('wellness-movement-activity')),
      'Cycling',
    );

    for (final String value in ['0', '481', 'text']) {
      await tester.enterText(
        find.byKey(const ValueKey<String>('wellness-movement-minutes')),
        value,
      );
      await tester.tap(find.widgetWithText(PrimaryButton, 'Add'));
      await tester.pumpAndSettle();
      expect(find.text('Enter 1 to 480 minutes'), findsOneWidget);
    }
    for (final String value in ['1', '480']) {
      if (value == '480') {
        await _openMovementSheet(tester);
        await tester.enterText(
          find.byKey(const ValueKey<String>('wellness-movement-activity')),
          'Cycling',
        );
      }
      await tester.enterText(
        find.byKey(const ValueKey<String>('wellness-movement-minutes')),
        value,
      );
      await tester.tap(find.widgetWithText(PrimaryButton, 'Add'));
      await tester.pumpAndSettle();
    }
    expect(repository.calls, ['movement:Cycling:1', 'movement:Cycling:480']);
  });

  testWidgets('skeleton and reduced-motion states settle without tickers', (
    tester,
  ) async {
    await usePhone(tester);
    await tester.pumpWidget(
      wellnessScreen(
        repository: FakeWellnessRepository(latency: const Duration(seconds: 1)),
      ),
    );
    await tester.pump();
    expect(find.byType(SkeletonCard), findsWidgets);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpWidget(
      wellnessScreen(
        disableAnimations: true,
        repository: FakeWellnessRepository(latency: Duration.zero),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.binding.transientCallbackCount, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('one column reflows at 320 dp and 200 percent text', (
    tester,
  ) async {
    await usePhone(tester, size: const Size(320, 640));
    await tester.pumpWidget(
      wellnessScreen(size: const Size(320, 640), textScale: 2),
    );
    await tester.pumpAndSettle();

    expect(find.byType(IntrinsicHeight), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('wellness hero and cards use both theme palettes', (
    tester,
  ) async {
    for (final ThemeMode mode in [ThemeMode.light, ThemeMode.dark]) {
      await usePhone(tester);
      await tester.pumpWidget(wellnessScreen(themeMode: mode));
      await tester.pumpAndSettle();
      final Scaffold scaffold = tester.widget(find.byType(Scaffold).first);
      final Color expected = mode == ThemeMode.dark
          ? AppTheme.dark.scaffoldBackgroundColor
          : AppTheme.light.scaffoldBackgroundColor;
      expect(scaffold.backgroundColor, expected);
      expect(find.text('Water'), findsOneWidget);
      expect(find.text('Goal reached'), findsNothing);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('survives 200 % text scale without overflow', (tester) async {
    await usePhone(tester);
    await tester.pumpWidget(wellnessScreen(textScale: 2));
    await tester.pumpAndSettle();

    await tester.dragUntilVisible(
      find.text('Water'),
      find.byType(Scrollable).first,
      const Offset(0, -300),
    );
    expect(find.text('Water'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('fits 320 dp at 200 % text scale', (tester) async {
    await usePhone(tester, size: const Size(320, 640));
    await tester.pumpWidget(wellnessScreen(textScale: 2));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'check-in choices and note remain usable at 320 dp and 200 % text',
    (tester) async {
      await usePhone(tester, size: const Size(320, 640));
      await tester.pumpWidget(
        wellnessScreen(size: const Size(320, 640), textScale: 2),
      );
      await tester.pumpAndSettle();
      await tester.dragUntilVisible(
        find.text('Check in'),
        find.byType(Scrollable).first,
        const Offset(0, -300),
      );
      expect(find.text('Very low'), findsOneWidget);
      expect(find.text('Great'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('selecting a check-in saves immediately and can be changed', (
    tester,
  ) async {
    final _RecordingWellnessRepository repository =
        _RecordingWellnessRepository();
    await usePhone(tester);
    await tester.pumpWidget(wellnessScreen(repository: repository));
    await tester.pumpAndSettle();
    final Finder choice = find.bySemanticsLabel('Very low');
    final Finder pageScroll = find.descendant(
      of: find.byType(ListView).first,
      matching: find.byType(Scrollable),
    );
    final ScrollPosition scrollPosition = tester
        .state<ScrollableState>(pageScroll.first)
        .position;
    scrollPosition.jumpTo(scrollPosition.maxScrollExtent);
    await tester.pumpAndSettle();
    await tester.ensureVisible(choice);
    await tester.pumpAndSettle();
    await tester.tap(choice);
    await tester.pumpAndSettle();
    expect(repository.calls, contains('checkin:1:none'));
    final Finder betterChoice = find.bySemanticsLabel('Good');
    scrollPosition.jumpTo(scrollPosition.maxScrollExtent);
    await tester.pumpAndSettle();
    await tester.ensureVisible(betterChoice);
    await tester.pumpAndSettle();
    await tester.tap(betterChoice);
    await tester.pumpAndSettle();
    expect(repository.calls, contains('checkin:4:none'));
  });
}
