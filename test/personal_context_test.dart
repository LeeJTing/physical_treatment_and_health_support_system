import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:physical_treatment_and_health_support_system/model/business_logic/health_insights_service/personal_context.dart';
import 'package:physical_treatment_and_health_support_system/model/entity/biometric_reading.dart';
import 'package:physical_treatment_and_health_support_system/model/entity/diet_plan.dart';
import 'package:physical_treatment_and_health_support_system/model/entity/enums.dart';
import 'package:physical_treatment_and_health_support_system/model/entity/food_item.dart';
import 'package:physical_treatment_and_health_support_system/model/entity/health_profile.dart';
import 'package:physical_treatment_and_health_support_system/model/entity/meal_log.dart';
import 'package:physical_treatment_and_health_support_system/model/entity/safety_limit.dart';
import 'package:physical_treatment_and_health_support_system/model/repository/auth_repository/fake_auth_repository.dart';
import 'package:physical_treatment_and_health_support_system/shared_client/api_client/api_client.dart';

void main() {
  final today = DateTime(2026, 12, 3);
  final now = DateTime(2026, 12, 3, 14);
  final start = DateTime(2026, 11, 30);

  test(
    'health evidence excludes sample, other-account and future readings',
    () {
      BiometricReading reading(
        String id,
        DateTime at, {
        String owner = 'private-owner',
        String? device,
      }) => BiometricReading(
        readingId: id,
        accountId: owner,
        metricType: MetricType.bloodPressure,
        primaryValue: 128,
        secondaryValue: 80,
        source: device == null ? ReadingSource.manual : ReadingSource.imported,
        recordedAt: at,
        sourceDevice: device,
      );

      final r = reading(
        'private-id',
        DateTime(2026, 12, 2, 7),
        device: 'device-model',
      );
      final report = PersonalContext.health(
        accountId: 'private-owner',
        start: start,
        asOf: now,
        evidenceUntil: now,
        readings: [
          r,
          r,
          reading('sample', today, device: 'presentation demo'),
          reading('other', today, owner: 'another-user'),
          reading('future', DateTime(2026, 12, 4)),
        ],
        meals: null,
        plans: [],
        sessions: [],
        checkIns: [],
        profile: null,
      );
      expect(report.start, start);
      expect(report.end, today);
      final rows = report.context['readings'] as List<Map<String, Object?>>;
      expect(rows.single['source'], 'wearable_estimate');
      expect(rows.single['primary_value'], 128);
      expect(rows.single['recorded_at'], startsWith('2026-12-02T07:00'));
      expect(report.context['coverage'], {
        'readings': true,
        'meals': false,
        'treatment': true,
        'recovery': true,
      });
      final encoded = jsonEncode(report.context);
      for (final text in [
        'private-owner',
        'private-id',
        'device-model',
        'presentation demo',
      ]) {
        expect(encoded, isNot(contains(text)));
      }
      expect(report.context['sample_only'], false);
    },
  );

  test(
    'projection reuses meal cutoffs and bars plans tied to an occupied slot',
    () {
      final rice = FoodItem.fromJson({
        'food_id': 'private-rice-id',
        'food_key': 'nasi_putih',
        'food_name': 'Private label',
        'food_category': 'Rice',
        'base_serving_g': 100,
        'energy_kcal_per_100g': 130,
        'carb_g_per_100g': 28,
        'protein_g_per_100g': 2.4,
      });
      final lunch = PlannedMeal.of(rice, today, MealSlot.lunch, 150);
      final meal = MealLog(
        mealId: 'private-log-id',
        accountId: 'private-owner',
        // Even if the meal slot differs, an explicit link reserves the plan slot.
        plannedMealId: lunch.plannedMealId,
        mealType: MealSlot.snack,
        entryMethod: EntryMethod.manual,
        consumedAt: DateTime(2026, 12, 3, 13),
        items: [MealItem.of(rice, grams: 90)],
      );
      final plan = DietPlan(
        dietPlanId: 'private-plan',
        accountId: 'private-owner',
        safetyLimitId: SafetyLimit.failSafeId,
        planType: PlanType.weekly,
        startDate: start,
        endDate: DateTime(2026, 12, 6),
        generatedAt: DateTime(2026, 11, 29),
        modelVersion: 'rules-fixture',
        meals: [lunch, PlannedMeal.of(rice, today, MealSlot.dinner, 150)],
      );
      final profile = HealthProfile(
        profileId: 'private-profile',
        accountId: 'private-owner',
        age: 25,
        gender: Gender.female,
        heightCm: 160,
        weightKg: 58,
        updatedAt: today,
      );
      final input = PersonalContext.diet(
        accountId: 'private-owner',
        start: start,
        asOf: now,
        meals: [
          meal,
          meal,
          meal.copyWith(accountId: 'another-user'),
          MealLog(
            mealId: 'sample-dinner',
            accountId: 'private-owner',
            mealType: MealSlot.dinner,
            entryMethod: EntryMethod.manual,
            consumedAt: today,
            items: [],
            modelVersion: 'presentation-demo-v1',
          ),
        ],
        plans: [
          plan,
          DietPlan(
            dietPlanId: 'sample-day',
            accountId: 'private-owner',
            safetyLimitId: SafetyLimit.failSafeId,
            planType: PlanType.daily,
            startDate: today,
            endDate: today,
            generatedAt: today,
            modelVersion: 'presentation-demo-v1',
            meals: [],
          ),
        ],
        profile: ProfileSnapshot(
          accountId: 'private-owner',
          profile: profile,
          safetyLimit: SafetyLimit.mostRestrictive(),
          status: ProfileStatus.stale,
        ),
      );
      Map<String, Object?> currentDay(PersonalReviewInput value) =>
          (value.context['days'] as List<Map<String, Object?>>)[3];
      List<Map<String, Object?>> planned(PersonalReviewInput value) =>
          currentDay(value)['planned'] as List<Map<String, Object?>>;
      expect(currentDay(input)['logs_loaded'], true);
      expect(currentDay(input)['logged'], hasLength(1));
      expect(planned(input).first['is_logged'], true);
      expect(planned(input).first['upcoming'], false);
      expect(planned(input).last['upcoming'], true);
      expect(input.context['profile'], isNull);
      expect(jsonEncode(input.context), isNot(contains('private-')));

      final late = input.forRequest(
        DateTime(2026, 12, 3, 21),
        focusDate: today,
      )!;
      expect(late.context['focus_date'], '2026-12-03');
      expect(planned(late).last['upcoming'], false);
      expect(late.fingerprint, isNot(input.fingerprint));
      expect(input.forRequest(DateTime(2026, 12, 4)), isNull);
    },
  );

  test(
    'memoises an owned request and discards it if the session changes',
    () async {
      final auth = FakeAuthRepository();
      final account = (await auth.login(
        'demo@apths.test',
        'password123',
      )).dataOrNull!;
      final cache = PersonalReviewCache();
      final response = Completer<http.Response>();
      final requestStarted = Completer<void>();
      var sent = 0;
      final api = ApiClient(
        baseUrl: 'http://127.0.0.1:8000',
        tokenProvider: () => 'isolated-fixture',
        httpClient: MockClient((request) async {
          sent++;
          expect(request.body, isNot(contains(account.accountId)));
          requestStarted.complete();
          return response.future;
        }),
      );
      final input = PersonalReviewInput(
        accountId: account.accountId,
        feature: 'health',
        start: start,
        end: today,
        context: {'readings': <Object>[]},
      );
      final first = cache.get(api, auth, input, now);
      expect(identical(cache.get(api, auth, input, now), first), true);
      await requestStarted.future;
      await auth.signOut();
      response.complete(
        http.Response(
          jsonEncode({
            'feature': 'health',
            'analysis_period': {
              'start_date': '2026-11-30',
              'end_date': '2026-12-03',
            },
            'generated_at': '2026-12-03T14:00:00Z',
            'source': 'rules',
            'overall_status': 'insufficient_data',
            'data_sufficiency': 'insufficient',
            'summary': 'No records.',
            'insights': [],
            'positive_progress': [],
            'missing_information': [],
          }),
          200,
        ),
      );
      expect(await first, isNull);
      expect(cache.latest, isNull);
      cache.invalidate();
      expect(await cache.get(api, auth, input, now), isNull);
      expect(sent, 1);
    },
  );
}
