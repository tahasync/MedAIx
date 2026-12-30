import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tahasync_medaix/features/reports/ui/explainability_card.dart';

void main() {
  testWidgets('only shows glossary terms supplied for the source', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: ExplainabilityCard(reason: 'Range comparison')),
      ),
    );
    await tester.tap(find.text('Why this insight?'));
    await tester.pumpAndSettle();
    expect(find.text('Glossary terms used'), findsNothing);
    expect(find.textContaining('HB: Hemoglobin'), findsNothing);
  });

  testWidgets('expands source abbreviations without adding unrelated terms', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: ExplainabilityCard(
            reason: 'Range comparison',
            matchedTerms: [
              {'original_term': 'MCV', 'plain_language': 'Cell size'},
            ],
          ),
        ),
      ),
    );
    await tester.tap(find.text('Why this insight?'));
    await tester.pumpAndSettle();
    expect(find.text('MCV: Mean Corpuscular Volume'), findsOneWidget);
    expect(find.text('HB: Hemoglobin'), findsNothing);
  });
}
