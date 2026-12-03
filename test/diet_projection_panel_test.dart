import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:physical_treatment_and_health_support_system/model/entity/personalised_review.dart';
import 'package:physical_treatment_and_health_support_system/view/common/personalised_review_panel.dart';

void main() {
  Future<void> showDay(WidgetTester tester, ProjectedNutrient nutrient) async {
    final day = DateTime(2026, 12, 3);
    final review = PersonalisedReview(
      start: day,
      end: day,
      generatedAt: day,
      usesAi: false,
      status: 'stable',
      sufficiency: 'partial',
      summary: '',
      insights: const [],
      progress: const [],
      missing: const [],
      projection: DailyNutritionProjection(day, const [], const [], [
        nutrient,
      ], const []),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: PersonalisedReviewPanel(
              request: Future.value(review),
              onRetry: () {},
              fallback: const SizedBox(),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('A day without a projection retains known logged intake', (
    tester,
  ) async {
    await showDay(
      tester,
      const ProjectedNutrient(metric: 'Protein', unit: 'g', logged: 15),
    );
    expect(find.text('Logged 15 g'), findsOneWidget);
    expect(
      find.text('There is no full-day estimate for this date.'),
      findsOneWidget,
    );
    expect(find.textContaining('Unavailable'), findsNothing);
  });

  testWidgets('A calculated zero is displayed as a real projected value', (
    tester,
  ) async {
    await showDay(
      tester,
      const ProjectedNutrient(
        metric: 'Sugar',
        unit: 'g',
        logged: 0,
        planned: 0,
        projected: 0,
      ),
    );
    expect(find.text('Projected 0 g'), findsOneWidget);
    expect(find.text('Projected daily intake'), findsOneWidget);
  });
}
