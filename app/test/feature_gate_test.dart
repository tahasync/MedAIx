/// Sprint gating: a build only shows the epics its sprint has delivered.
/// These tests run at the real [kBuildSprint] (no override), so bumping the
/// build sprint is what un-gates a feature — nothing else.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:tahasync_medaix/core/features.dart';
import 'package:tahasync_medaix/core/router.dart';
import 'package:tahasync_medaix/core/widgets/widgets.dart';

import 'support/test_app.dart';

void main() {
  test('component gallery route is omitted from production builds', () {
    expect(galleryRoutesForBuild(debugBuild: false), isEmpty);
    expect(galleryRoutesForBuild(debugBuild: true), hasLength(1));
  });

  test('this build stays within the Sprint 6 semester gate', () {
    const FeatureFlags f = FeatureFlags(kBuildSprint);
    expect(kBuildSprint, inInclusiveRange(5, 6));
    expect(f.trends, isTrue);
    expect(f.wellness, isTrue);
    expect(f.meds, isFalse);
    expect(f.scan, isFalse);
    expect(f.doctorMatch, isFalse);
    expect(f.share, isFalse);
    expect(f.doctorPortal, isFalse);
    expect(f.reminders, isFalse);
    expect(f.dataExport, isFalse);
  });

  test('Sprint 6 keeps later epics off', () {
    const FeatureFlags f = FeatureFlags(6);
    expect(f.trends, isTrue);
    expect(f.wellness, isTrue);
    expect(f.meds, isFalse);
    expect(f.scan, isFalse);
    expect(f.doctorMatch, isFalse);
    expect(f.share, isFalse);
    expect(f.doctorPortal, isFalse);
    expect(f.reminders, isFalse);
    expect(f.dataExport, isFalse);
  });

  test('flags switch on at their roadmap sprint', () {
    expect(const FeatureFlags(4).wellness, isTrue);
    expect(const FeatureFlags(8).meds, isFalse);
    expect(const FeatureFlags(9).meds, isTrue);
    expect(const FeatureFlags(9).scan, isFalse);
    expect(const FeatureFlags(10).scan, isTrue);
    expect(const FeatureFlags(11).doctorMatch, isTrue);
    expect(const FeatureFlags(12).share, isTrue);
    expect(const FeatureFlags(13).doctorPortal, isTrue);
    expect(const FeatureFlags(13).reminders, isTrue);
    expect(const FeatureFlags(13).dataExport, isTrue);
    expect(const FeatureFlags(5).healthConnect, isTrue);
    expect(const FeatureFlags(5, healthConnect: true).healthConnect, isTrue);
    expect(const FeatureFlags.all().sprint, kAllSprints);
  });

  testWidgets('the nav shows only delivered tabs', (tester) async {
    await usePhone(tester);
    await tester.pumpWidget(
      testApp(overrides: fakeOverrides(sprint: kBuildSprint)),
    );
    await tester.pumpAndSettle();

    expect(find.byType(FloatingNav), findsOneWidget);
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Reports'), findsOneWidget);
    expect(find.text('More'), findsOneWidget);
    expect(find.text('Meds'), findsNothing);
    expect(find.text('Wellness'), findsOneWidget);
  });

  testWidgets('Home offers upload and trends, no later-sprint tiles', (
    tester,
  ) async {
    await usePhone(tester);
    await tester.pumpWidget(
      testApp(overrides: fakeOverrides(sprint: kBuildSprint)),
    );
    await tester.pumpAndSettle();

    expect(find.text('Add a report'), findsWidgets);
    expect(find.text('See my trends'), findsOneWidget);
    expect(find.text('Check medicines'), findsNothing);
    expect(find.text('Scan medicine'), findsNothing);
    expect(find.text('Find a doctor'), findsNothing);
    expect(find.textContaining('Habit score'), findsOneWidget);
    expect(find.bySemanticsLabel('Reminders'), findsNothing);
  });

  testWidgets('a gated route lands on Home', (tester) async {
    await usePhone(tester);
    await tester.pumpWidget(
      testAppAt('/meds', overrides: fakeOverrides(sprint: kBuildSprint)),
    );
    await tester.pumpAndSettle();

    expect(find.text('Medicine check'), findsNothing);
    expect(find.text('See my trends'), findsOneWidget);
  });

  testWidgets('a delivered sub-route still opens', (tester) async {
    await usePhone(tester);
    await tester.pumpWidget(
      testAppAt(
        '/reports/trends',
        overrides: fakeOverrides(sprint: kBuildSprint),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('trend'), findsWidgets);
    expect(find.text('See my trends'), findsNothing);
  });

  testWidgets(
    'Settings keeps reminders visible when optional rows are hidden',
    (tester) async {
      await usePhone(tester);
      await tester.pumpWidget(
        testAppAt('/settings', overrides: fakeOverrides(sprint: kBuildSprint)),
      );
      await tester.pumpAndSettle();

      expect(find.text('Dark appearance'), findsOneWidget);
      expect(find.text('Reminders & notifications'), findsOneWidget);
      expect(find.text('Records'), findsNothing);
      expect(find.text('Share with doctor'), findsNothing);
      expect(find.text('Doctor portal'), findsNothing);
      expect(find.text('Export my data'), findsNothing);
    },
  );

  testWidgets('a demo build (all sprints) shows all five tabs', (tester) async {
    await usePhone(tester);
    await tester.pumpWidget(testApp());
    await tester.pumpAndSettle();

    for (final String tab in ['Home', 'Reports', 'Meds', 'Wellness', 'More']) {
      expect(find.text(tab), findsOneWidget, reason: tab);
    }
  });
}
