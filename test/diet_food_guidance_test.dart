import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:physical_treatment_and_health_support_system/model/business_logic/diet_insights_service/diet_food_guidance_service.dart';
import 'package:physical_treatment_and_health_support_system/model/business_logic/diet_insights_service/plan_comparison_service.dart';
import 'package:physical_treatment_and_health_support_system/model/business_logic/health_insights_service/health_guidance_service.dart';
import 'package:physical_treatment_and_health_support_system/model/business_logic/suitability_service/suitability_service.dart';
import 'package:physical_treatment_and_health_support_system/model/entity/diet_food_guidance.dart';
import 'package:physical_treatment_and_health_support_system/model/entity/diet_plan.dart';
import 'package:physical_treatment_and_health_support_system/model/entity/enums.dart';
import 'package:physical_treatment_and_health_support_system/model/entity/food_item.dart';
import 'package:physical_treatment_and_health_support_system/model/entity/lookups.dart';
import 'package:physical_treatment_and_health_support_system/model/entity/meal_log.dart';
import 'package:physical_treatment_and_health_support_system/model/entity/safety_limit.dart';
import 'package:physical_treatment_and_health_support_system/shared_client/api_client/api_client.dart';
import 'package:physical_treatment_and_health_support_system/view/common/diet_food_guidance.dart';
import '../integration_test/support/plan_comparison_fixture.dart';

void main() {
  final start = DateTime(2026, 11, 16), now = DateTime(2026, 11, 20, 22);
  final rice = PlanComparisonFixture.rice, tea = PlanComparisonFixture.tea;
  final tofu = FoodItem.fromJson({
    'food_id': 'tofu',
    'food_key': 'tofu',
    'food_name': 'Tofu',
    'food_category': 'Protein',
    'base_serving_g': 100,
    'energy_kcal_per_100g': 80,
    'protein_g_per_100g': 8,
    'sodium_mg_per_100g': 10,
    'restrictions': ['SOY'],
  });
  DietContext context({bool failSafe = false, bool restricted = false}) =>
      DietContext(
        limit: SafetyLimit.mostRestrictive(),
        age: 21,
        gender: Gender.male,
        weightKg: 65,
        heightCm: 180,
        failSafe: failSafe,
        restrictions: restricted
            ? const [
                DietaryRestriction(1, 'SOY', 'Soy', RestrictionType.allergy),
              ]
            : const [],
      );
  MealLog meal(
    int d, {
    String account = 'a',
    bool sweet = true,
    double riceG = 100,
  }) => MealLog(
    mealId: '$account-$d',
    accountId: account,
    mealType: MealSlot.lunch,
    entryMethod: EntryMethod.manual,
    consumedAt: start.add(Duration(days: d, hours: 13)),
    items: [
      MealItem.of(rice, grams: riceG),
      if (sweet) MealItem.of(tea, grams: 250),
    ],
  );
  DietFoodGuidance build(
    List<MealLog> meals, {
    DietContext? ctx,
    bool latePlan = false,
  }) {
    final p = DietPlan(
      dietPlanId: 'p',
      accountId: 'a',
      safetyLimitId: 's',
      planType: PlanType.weekly,
      startDate: start,
      endDate: start.add(const Duration(days: 6)),
      generatedAt: latePlan ? now : start.subtract(const Duration(days: 1)),
      modelVersion: 'test',
      meals: [
        for (var i = 0; i < 7; i++) ...[
          PlannedMeal.of(
            rice,
            start.add(Duration(days: i)),
            MealSlot.lunch,
            100,
          ),
          PlannedMeal.of(
            tofu,
            start.add(Duration(days: i)),
            MealSlot.lunch,
            100,
          ),
        ],
      ],
    );
    final comparison = const PlanComparisonService().build(
      accountId: 'a',
      start: start,
      now: now,
      meals: meals,
      plans: {for (var i = 0; i < 7; i++) start.add(Duration(days: i)): p},
    );
    return const DietFoodGuidanceService().build(
      comparison: comparison,
      meals: meals,
      plans: [p],
      accountId: 'a',
      now: now,
      context: ctx,
    );
  }

  test(
    'specific food, portion and reason; over-limit day offers a conditional swap',
    () {
      final d = build([meal(0)], ctx: context()).days.first;
      final less = d.actions.firstWhere((a) => a.foodName == 'Teh tarik');
      expect(less.kind, FoodGuidanceKind.replace);
      expect(less.loggedG, 250);
      final more = d.actions.firstWhere((a) => a.foodName == 'Tofu');
      expect(more.suggestedG, 100);
      expect(more.reason, contains('8.0 g protein'));
      expect(more.reason, contains('Only if replacing the 250 g Teh tarik'));
      expect(d.conclusion, contains('Partial day'));
      expect(d.conclusion, contains('30.0 / 25.0 g'));
    },
  );
  test('weekly frequencies and gram totals use recorded occurrences only', () {
    final r = build([meal(0), meal(1)], ctx: context());
    final p = r.priorities.firstWhere((p) => p.title.contains('Tofu'));
    expect(p.dates, [start, start.add(const Duration(days: 1))]);
    expect(p.coverage, contains('2 recorded meals across 2 days'));
    expect(p.weeklyDifference, contains('200 g in total'));
    expect(p.example.summary, contains('8.0 g protein'));
    expect(r.days[2].actions, isEmpty);
    expect(r.days[2].conclusion, contains('Intake is unknown'));
  });

  testWidgets(
    'diet AI selects reviewed portions and preserves a conditional swap',
    (tester) async {
      final guidance = build([meal(0), meal(1)], ctx: context());
      final session = GuidanceSession();
      addTearDown(session.close);
      var calls = 0;
      final api = ApiClient(
        baseUrl: 'http://isolated.test',
        tokenProvider: () => 'fixture',
        httpClient: MockClient((request) async {
          expect(request.url.path, '/health-guidance/diet');
          final days = calls == 0 ? 2 : 1;
          expect(jsonDecode(request.body), {
            'choices': [
              {'kind': 'restore', 'focus': 'protein', 'days': days},
              {'kind': 'replace', 'focus': 'suitability', 'days': days},
            ],
          });
          return http.Response(
            jsonEncode({
              'selected_indices': [1, 0],
              'selection_confidence': calls++ == 0 ? 0.79 : 0.94,
            }),
            200,
          );
        }),
      );
      Future<void> open(DateTime? day) => tester.pumpWidget(
        Provider<ApiClient>.value(
          value: api,
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: DietFoodGuidanceBody(
                  guidance,
                  selectedDay: day,
                  guidanceSession: session,
                ),
              ),
            ),
          ),
        ),
      );
      await open(null);
      await tester.pumpAndSettle();
      expect(find.text('AI suggested next steps'), findsNothing);
      expect(find.text('Suggested next steps'), findsOneWidget);
      expect(find.text('Weekly priorities'), findsOneWidget);
      expect(find.text('What to eat more of'), findsOneWidget);
      expect(find.text('What to eat less of or replace'), findsOneWidget);
      expect(
        find.textContaining('Only if replacing the 250 g Teh tarik'),
        findsOneWidget,
      );
      expect(
        find.textContaining('Tofu — 0 g logged; review 100 g'),
        findsWidgets,
      );

      await open(start);
      await tester.pumpAndSettle();
      expect(calls, 2);
      expect(find.text('AI suggested next steps'), findsOneWidget);
      await open(null);
      await tester.pumpAndSettle();
      expect(calls, 2);
      expect(find.text('Suggested next steps'), findsOneWidget);
    },
  );
  testWidgets('weekly food card separates a dinner portion from its meal evidence', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 780);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final day = DateTime(2026, 11, 30);
    const action = FoodGuidanceAction(foodKey: 'mixed_veg', foodName: 'Stir-fried mixed vegetables',
      slot: MealSlot.dinner, kind: FoodGuidanceKind.reduce, focus: FoodGuidanceFocus.sodium,
      loggedG: 272.6, suggestedG: 188, summary: 'Estimated reduction: 63 kcal, 119 mg sodium.',
      reason: 'Return toward the saved dinner portion.');
    final guidance = DietFoodGuidance('Based on recorded portions.', [], [
      WeeklyFoodPriority(action, day, [day], 1, 84.6),
    ]);
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: ListView(
      key: const PageStorageKey('weekly-review-regression'),
      controller: scroll,
      padding: const EdgeInsets.all(16),
      children: [const SizedBox(height: 1800), DietFoodGuidanceBody(guidance),
        const SizedBox(height: 1800)],
    ))));
    scroll.jumpTo(1800);
    await tester.pumpAndSettle();
    for (final label in ['Stir-fried mixed vegetables', 'Dinner · 30 Nov', 'Recorded',
      '272.6 g', 'Suggested portion', '188 g', '1 recorded meal across 1 day', action.summary]) {
      expect(find.text(label), findsOneWidget);
    }
    await tester.tap(find.text('Supporting meals'));
    await tester.pumpAndSettle();
    expect(find.text('30 Nov'), findsOneWidget);
    scroll.jumpTo(0);
    await tester.pumpAndSettle();
    scroll.jumpTo(1800);
    await tester.pumpAndSettle();
    expect(find.text('30 Nov'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('changed restrictions reject an old planned food', () {
    final r = build([meal(0, sweet: false)], ctx: context(restricted: true));
    expect(
      r.days.first.actions.where((a) => a.kind == FoodGuidanceKind.restore),
      isEmpty,
    );
  });
  test('missing or unreadable profile withholds personalised amounts', () {
    for (final ctx in [
      null,
      context(failSafe: true),
      DietContext(limit: SafetyLimit.mostRestrictive()),
    ]) {
      final r = build([meal(0)], ctx: ctx);
      expect(r.days.first.actions, isEmpty);
      expect(r.days.first.conclusion, contains('profile is unavailable'));
    }
  });
  test('later-created plan never generates restorative adherence advice', () {
    final r = build([meal(0, sweet: false)], ctx: context(), latePlan: true);
    expect(r.days.first.actions, isEmpty);
  });
  test(
    'duplicates, another account and future logs cannot inflate guidance',
    () {
      final r = build([
        meal(0),
        meal(0),
        meal(0, account: 'b'),
        meal(6),
      ], ctx: context());
      expect(r.priorities.every((p) => p.dates.length == 1), isTrue);
      expect(r.days.length, 5);
      expect(r.days.first.actions.first.loggedG, 250);
    },
  );
  test('no extra food is proposed above the current daily energy budget', () {
    final r = build([meal(0, sweet: false, riceG: 2000)], ctx: context());
    expect(
      r.days.first.actions.where((a) => a.kind == FoodGuidanceKind.restore),
      isEmpty,
    );
  });
}
