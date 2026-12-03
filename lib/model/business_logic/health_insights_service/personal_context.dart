import 'dart:convert';

import 'package:physical_treatment_and_health_support_system/core/constants/app_constants.dart';
import 'package:physical_treatment_and_health_support_system/model/business_logic/diet_insights_service/plan_comparison_service.dart';
import 'package:physical_treatment_and_health_support_system/model/business_logic/diet_planner_service/diet_planner_service.dart';
import 'package:physical_treatment_and_health_support_system/model/business_logic/health_insights_service/health_insights_service.dart';
import 'package:physical_treatment_and_health_support_system/model/business_logic/health_insights_service/personal_guidance_service.dart';
import 'package:physical_treatment_and_health_support_system/model/entity/biometric_reading.dart';
import 'package:physical_treatment_and_health_support_system/model/entity/diet_plan.dart';
import 'package:physical_treatment_and_health_support_system/model/entity/enums.dart';
import 'package:physical_treatment_and_health_support_system/model/entity/food_item.dart';
import 'package:physical_treatment_and_health_support_system/model/entity/health_insights.dart';
import 'package:physical_treatment_and_health_support_system/model/entity/health_profile.dart';
import 'package:physical_treatment_and_health_support_system/model/entity/meal_log.dart';
import 'package:physical_treatment_and_health_support_system/model/entity/patient_treatment_plan.dart';
import 'package:physical_treatment_and_health_support_system/model/entity/personalised_review.dart';
import 'package:physical_treatment_and_health_support_system/model/entity/recovery_check_in.dart';
import 'package:physical_treatment_and_health_support_system/model/entity/rehab_info.dart';
import 'package:physical_treatment_and_health_support_system/model/entity/safety_limit.dart';
import 'package:physical_treatment_and_health_support_system/model/repository/auth_repository/i_auth_repository.dart';
import 'package:physical_treatment_and_health_support_system/shared_client/api_client/api_client.dart';

/// A bounded, identifier-free payload assembled from one authenticated snapshot.
/// The owner is checked locally before and after calling the guidance service.
class PersonalReviewInput {
  final String accountId, feature;
  final DateTime start, end;
  final Map<String, Object?> context;

  PersonalReviewInput({
    required this.accountId,
    required this.feature,
    required this.start,
    required this.end,
    required this.context,
  });

  late final String fingerprint = jsonEncode([
    accountId,
    feature,
    start.toIso8601String(),
    end.toIso8601String(),
    {
      ...context,
      if (context['as_of'] case final String asOf)
        'as_of': asOf.substring(0, 13),
    },
  ]);

  PersonalReviewInput? forRequest(DateTime now, {DateTime? focusDate}) {
    if (feature == 'health') {
      return PersonalReviewInput(
        accountId: accountId,
        feature: feature,
        start: start,
        end: end,
        context: {...context, 'as_of': PersonalContext._localTime(now)},
      );
    }
    final today = PersonalContext._day(now);
    if (context['today'] != PersonalContext._date(today)) return null;
    final focus = focusDate == null ? null : PersonalContext._day(focusDate);
    final days = context['days'] as List<Map<String, Object?>>;
    return PersonalReviewInput(
      accountId: accountId,
      feature: feature,
      start: start,
      end: end,
      context: {
        ...context,
        if (focus != null && !focus.isBefore(start) && !focus.isAfter(end))
          'focus_date': PersonalContext._date(focus),
        'days': [
          for (final day in days)
            if (day['date'] != context['today'])
              day
            else
              {
                ...day,
                'planned': [
                  for (final row
                      in day['planned'] as List<Map<String, Object?>>)
                    {
                      ...row,
                      'upcoming':
                          row['upcoming'] == true &&
                          (DietPlannerService.deadlineOf(
                                MealSlot.fromDb(row['slot'] as String),
                                today,
                              )?.isAfter(now) ??
                              false),
                    },
                ],
              },
        ],
      },
    );
  }
}

/// Keep accepted guidance in memory for unchanged inputs. Discard in-flight
/// work on refresh, retry, sign-out or disposal.
class PersonalReviewCache {
  String? _requestKey, _acceptedKey;
  Future<PersonalisedReview?>? _future;
  PersonalisedReview? _accepted, _latest;
  DateTime? _acceptedAt, _requestedAt;
  int _revision = 0;
  bool _pending = false;

  PersonalisedReview? get latest => _latest;

  void invalidate({bool reuseAccepted = false}) {
    _revision++;
    _future = null;
    _requestKey = null;
    _requestedAt = null;
    _latest = null;
    _pending = false;
    if (!reuseAccepted) {
      _accepted = null;
      _acceptedAt = null;
      _acceptedKey = null;
    }
  }

  Future<PersonalisedReview?> get(
    ApiClient api,
    IAuthRepository auth,
    PersonalReviewInput input,
    DateTime now,
  ) {
    final key = '${api.baseUrl}|${input.fingerprint}';
    if (key == _requestKey &&
        _future != null &&
        _requestedAt != null &&
        !now.isBefore(_requestedAt!) &&
        now.difference(_requestedAt!) < const Duration(minutes: 10)) {
      if (_pending) return _future!;
      final revision = _revision;
      return _future!.then((result) async {
        final current = (await auth.currentAccount()).dataOrNull;
        if (revision != _revision) return null;
        if (current?.accountId != input.accountId || !api.hasAccessToken) {
          invalidate();
          return null;
        }
        return result;
      });
    }

    final revision = ++_revision;
    _requestKey = key;
    _requestedAt = now;
    _latest = null;
    _pending = true;
    return _future = () async {
      Future<bool> stillOwnsSnapshot() async {
        if (revision != _revision) return false;
        final account = (await auth.currentAccount()).dataOrNull;
        return revision == _revision &&
            account?.accountId == input.accountId &&
            api.hasAccessToken &&
            key == '${api.baseUrl}|${input.fingerprint}';
      }

      try {
        if (!await stillOwnsSnapshot()) return null;
        if (_acceptedKey == key &&
            _acceptedAt != null &&
            !now.isBefore(_acceptedAt!) &&
            now.difference(_acceptedAt!) < const Duration(minutes: 10)) {
          return _latest = _accepted;
        }
        final response = await PersonalGuidanceService(api).review(
          feature: input.feature,
          start: input.start,
          end: input.end,
          context: input.context,
        );
        if (!await stillOwnsSnapshot()) return null;
        _latest = response;
        if (response != null &&
            response.usesAi &&
            response.warning == null &&
            response.status != 'urgent') {
          _accepted = response;
          _acceptedAt = now;
          _acceptedKey = key;
        }
        return response;
      } catch (_) {
        return null;
      } finally {
        if (revision == _revision) _pending = false;
      }
    }();
  }
}

class PersonalContext {
  const PersonalContext._();

  static final _code = RegExp(r'^[A-Z][A-Z0-9_]{0,39}$');
  static final _foodCode = RegExp(r'^[a-z0-9_-]{1,64}$');

  static DateTime _day(DateTime at) => HealthInsightsService.day(at);
  static String _date(DateTime at) =>
      _day(at).toIso8601String().substring(0, 10);
  static String _localTime(DateTime at) => at.toLocal().toIso8601String();
  static DateTime _shiftDay(DateTime day, int by) =>
      DateTime(day.year, day.month, day.day + by);

  static List<String> _codes(Iterable<String> values) =>
      values.where(_code.hasMatch).toSet().toList()..sort();

  static HealthProfile? _profileFor(String owner, ProfileSnapshot? snapshot) {
    final profile = snapshot?.profile;
    return snapshot?.accountId == owner &&
            profile?.accountId == owner &&
            (snapshot?.status == ProfileStatus.complete ||
                snapshot?.status == ProfileStatus.stale ||
                snapshot?.status == ProfileStatus.incomplete)
        ? profile
        : null;
  }

  static Map<String, Object?> _healthProfile(HealthProfile p) => {
    if (p.age case final age?
        when age >= AppConstants.ageMin && age <= AppConstants.ageMax)
      'age': age,
    'gender': p.gender?.db,
    if (_isWithin(p.heightCm, AppConstants.heightMin, AppConstants.heightMax))
      'height_cm': p.heightCm,
    if (_isWithin(p.weightKg, AppConstants.weightMin, AppConstants.weightMax))
      'weight_kg': p.weightKg,
    'condition_codes': _codes(p.conditions.map((item) => item.conditionCode)),
    'limitation_codes': _codes(
      p.limitations.map((item) => item.limitationCode),
    ),
  };

  static SafetyLimit? _currentLimit(
    ProfileSnapshot? snapshot,
    HealthProfile? profile,
  ) {
    final limit = snapshot?.safetyLimit;
    return snapshot?.status == ProfileStatus.complete &&
            profile != null &&
            limit != null &&
            limit.isCurrent &&
            limit.safetyLimitId != SafetyLimit.failSafeId &&
            limit.profileId == profile.profileId
        ? limit
        : null;
  }

  static String _readingSource(BiometricReading reading) {
    if (reading.source == ReadingSource.manual) return 'manual';
    // Tracking persists named direct-watch imports and treats them as estimates.
    // Legacy unnamed imports do not carry a verified producer.
    return reading.sourceDevice?.trim().isNotEmpty == true
        ? 'wearable_estimate'
        : 'imported_unknown';
  }

  static bool _isWithin(num? value, num min, num max) =>
      value != null && value.isFinite && value >= min && value <= max;
  static bool _validPortion(double value) =>
      value.isFinite && value > 0 && value <= 10000;
  static bool _validNutrients(Nutrients nutrients) => nutrients
      .toJson()
      .values
      .every((value) => value is num && _isWithin(value, 0, 100000));

  static List<MealLog> _ownedMeals(
    String accountId,
    List<MealLog>? meals,
    DateTime from,
    DateTime to,
  ) => ({
    for (final meal in meals ?? const <MealLog>[])
      if (meal.accountId == accountId &&
          !meal.consumedAt.isBefore(from) &&
          !meal.consumedAt.isAfter(to))
        meal.mealId: meal,
  }.values.toList()..sort((a, b) => a.consumedAt.compareTo(b.consumedAt)));

  static PersonalReviewInput health({
    required String accountId,
    required DateTime start,
    required DateTime asOf,
    required DateTime evidenceUntil,
    required List<BiometricReading>? readings,
    required List<MealLog>? meals,
    required List<PatientTreatmentPlan>? plans,
    required List<ExerciseEvidence>? sessions,
    required List<RecoveryCheckIn>? checkIns,
    required ProfileSnapshot? profile,
  }) {
    final profileData = _profileFor(accountId, profile);
    final limit = _currentLimit(profile, profileData);
    final end = _day(evidenceUntil);
    final from = _shiftDay(end, -44);
    final ownedReadings = ({
      for (final reading in readings ?? const <BiometricReading>[])
        if (reading.accountId == accountId &&
            !reading.recordedAt.isBefore(from) &&
            !reading.recordedAt.isAfter(evidenceUntil) &&
            reading.primaryValue.isFinite &&
            (reading.secondaryValue?.isFinite ?? true) &&
            reading.isPlausible() &&
            reading.isValidBloodPressure())
          reading.duplicateKey(): reading,
    }.values.toList()..sort((a, b) => b.recordedAt.compareTo(a.recordedAt)));
    final evidenceMeals = _ownedMeals(
      accountId,
      meals,
      _shiftDay(_day(start), -7),
      evidenceUntil,
    );
    final ownedPlans =
        (plans ?? const <PatientTreatmentPlan>[])
            .where(
              (plan) =>
                  plan.accountId == accountId &&
                  !plan.selectedAt.isAfter(evidenceUntil),
            )
            .toList()
          ..sort((a, b) => b.selectedAt.compareTo(a.selectedAt));
    final includedPlans = ownedPlans.take(64).toList();
    final planIndices = {
      for (var index = 0; index < includedPlans.length; index++)
        includedPlans[index].patientPlanId: index,
    };
    final ownedChecks = ({
      for (final check in checkIns ?? const <RecoveryCheckIn>[])
        if (check.accountId == accountId &&
            planIndices.containsKey(check.patientPlanId) &&
            !_day(check.date).isBefore(from) &&
            !_day(check.date).isAfter(end) &&
            check.pain >= 0 &&
            check.pain <= 10 &&
            check.stiffness >= 0 &&
            check.stiffness <= 10 &&
            check.difficulty >= 1 &&
            check.difficulty <= 5)
          (check.patientPlanId, _day(check.date)): check,
    }.values.toList()..sort((a, b) => b.date.compareTo(a.date)));
    final ownedSessions =
        ({
          for (final evidence in sessions ?? const <ExerciseEvidence>[])
            if (evidence.session.accountId == accountId &&
                evidence.session.isCompleted() &&
                planIndices.containsKey(evidence.session.patientPlanId) &&
                evidence.session.completedAt != null &&
                !evidence.session.completedAt!.isBefore(from) &&
                !evidence.session.completedAt!.isAfter(evidenceUntil))
              evidence.session.sessionId: evidence,
        }.values.toList()..sort(
          (a, b) => b.session.completedAt!.compareTo(a.session.completedAt!),
        ));
    final realMeals = <DateTime, List<MealLog>>{};
    final excludedMealDays = <DateTime>{};
    for (final meal in evidenceMeals) {
      final date = _day(meal.consumedAt);
      if (HealthInsightsService.demoMeal(meal) ||
          meal.items.isEmpty ||
          meal.items.any((item) => !_validNutrients(item.nutrients))) {
        excludedMealDays.add(date);
      } else {
        (realMeals[date] ??= []).add(meal);
      }
    }
    final validMealDays = realMeals.entries
        .where((entry) => !excludedMealDays.contains(entry.key))
        .toList();
    final realReadings = ownedReadings
        .where((reading) => !HealthInsightsService.demoReading(reading))
        .take(2000)
        .toList();
    final realChecks = ownedChecks
        .where((check) => !check.isDemo)
        .take(100)
        .toList();
    final realSessions = ownedSessions
        .where((session) => !session.isDemo)
        .take(500)
        .toList();
    final hasSample =
        ownedReadings.any(HealthInsightsService.demoReading) ||
        ownedChecks.any((check) => check.isDemo) ||
        ownedSessions.any((session) => session.isDemo) ||
        evidenceMeals.any(HealthInsightsService.demoMeal);
    return PersonalReviewInput(
      accountId: accountId,
      feature: 'health',
      start: _day(start),
      end: end,
      context: {
        'as_of': _localTime(asOf),
        if (profileData != null)
          'profile': {
            ..._healthProfile(profileData),
            if (limit != null && _isWithin(limit.dailySodiumLimitMg, 1, 4000))
              'daily_sodium_limit_mg': limit.dailySodiumLimitMg,
          },
        'readings': [
          for (final reading in realReadings)
            {
              'metric_type': reading.metricType.db,
              'recorded_at': _localTime(reading.recordedAt),
              'primary_value': reading.primaryValue,
              if (reading.metricType == MetricType.bloodPressure)
                'secondary_value': reading.secondaryValue,
              if (reading.metricType == MetricType.bloodGlucose)
                'measurement_context': reading.measurementContext?.db,
              'source': _readingSource(reading),
            },
        ],
        'check_ins': [
          for (final check in realChecks)
            {
              'plan_index': planIndices[check.patientPlanId],
              'date': _date(check.date),
              'pain': check.pain,
              'stiffness': check.stiffness,
              'difficulty': check.difficulty,
            },
        ],
        'sessions': [
          for (final session in realSessions)
            {
              'plan_index': planIndices[session.session.patientPlanId],
              'completed_at': _localTime(session.session.completedAt!),
            },
        ],
        'plans': [
          for (final plan in includedPlans)
            {
              'plan_index': planIndices[plan.patientPlanId],
              'stage': plan.plan.recoveryStage.db,
              if (RehabInfo.goals.contains(plan.plan.goal))
                'goal': plan.plan.goal,
              'active': plan.isActive(),
            },
        ],
        'meal_days': [
          for (final entry in validMealDays)
            {
              'date': _date(entry.key),
              'main_meals': entry.value
                  .map((meal) => meal.mealType)
                  .where((slot) => slot != MealSlot.snack)
                  .toSet()
                  .length,
              'sodium_mg': entry.value.fold(
                0.0,
                (value, meal) => value + meal.totalSodiumMg,
              ),
              'protein_g': entry.value.fold(
                0.0,
                (value, meal) => value + meal.totals.proteinG,
              ),
            },
        ],
        'coverage': {
          'readings': readings != null,
          'meals': meals != null,
          'treatment':
              plans != null &&
              sessions != null &&
              ownedPlans.length <= includedPlans.length,
          'recovery': checkIns != null,
        },
        'sample_only':
            hasSample &&
            realReadings.isEmpty &&
            realChecks.isEmpty &&
            realSessions.isEmpty &&
            validMealDays.isEmpty,
      },
    );
  }

  static PersonalReviewInput diet({
    required String accountId,
    required DateTime start,
    required DateTime asOf,
    required List<MealLog> meals,
    required List<DietPlan>? plans,
    required ProfileSnapshot? profile,
  }) {
    final firstDay = _day(start);
    final end = _shiftDay(firstDay, 6);
    final today = _day(asOf);
    final until = end.isBefore(today)
        ? _shiftDay(end, 1).subtract(const Duration(microseconds: 1))
        : asOf;
    final ownedLogs = _ownedMeals(accountId, meals, firstDay, until);
    final actualLogs = ownedLogs
        .where((meal) => !HealthInsightsService.demoMeal(meal))
        .toList();
    final actualPlans = plans
        ?.where((plan) => !plan.modelVersion.startsWith('presentation-demo'))
        .toList();
    final healthProfile = profile?.status == ProfileStatus.complete
        ? _profileFor(accountId, profile)
        : null;
    final limit = _currentLimit(profile, healthProfile);
    final days = [
      for (var index = 0; index < 7; index++)
        _dietDay(
          _shiftDay(firstDay, index),
          asOf,
          today,
          actualLogs,
          actualPlans,
          accountId,
        ),
    ];
    return PersonalReviewInput(
      accountId: accountId,
      feature: 'diet',
      start: firstDay,
      end: end,
      context: {
        'today': _date(asOf),
        if (healthProfile != null)
          'profile': {
            'age': healthProfile.age,
            'gender': healthProfile.gender?.db.toUpperCase(),
            'height_cm': healthProfile.heightCm,
            'weight_kg': healthProfile.weightKg,
            'conditions': _codes(
              healthProfile.conditions.map((item) => item.conditionCode),
            ),
            'restrictions': _codes(
              healthProfile.restrictions.map((item) => item.restrictionCode),
            ),
            'limitations': _codes(
              healthProfile.limitations.map((item) => item.limitationCode),
            ),
            if (limit != null &&
                _isWithin(limit.dailyCalorieTarget, 1, 15000) &&
                _isWithin(limit.dailySodiumLimitMg, 1, 4000) &&
                _isWithin(limit.dailySugarLimitG, 0.01, 100))
              'limits': {
                'daily_calorie_target': limit.dailyCalorieTarget,
                'daily_sodium_limit_mg': limit.dailySodiumLimitMg,
                'daily_sugar_limit_g': limit.dailySugarLimitG,
              },
          },
        'days': days,
      },
    );
  }

  static Map<String, Object?> _dietDay(
    DateTime day,
    DateTime asOf,
    DateTime today,
    List<MealLog> recentMeals,
    List<DietPlan>? plans,
    String accountId,
  ) {
    final logs = recentMeals.where((meal) => _day(meal.consumedAt) == day);
    var logsLoaded = true;
    final logged = <Map<String, Object?>>[];
    final linkedPlanRows = <String>{};
    final occupiedSlots = <MealSlot>{};
    final knownRows = <String>{};
    for (final meal in logs) {
      occupiedSlots.add(meal.mealType);
      if (meal.plannedMealId case final linked?) linkedPlanRows.add(linked);
      if (meal.items.isEmpty) {
        logsLoaded = false;
        continue;
      }
      for (final item in meal.items) {
        if (!knownRows.add(item.mealItemId)) continue;
        if (logged.length >= 150 || !_validPortion(item.portionSizeG)) {
          logsLoaded = false;
          continue;
        }
        final validNutrients = _validNutrients(item.nutrients);
        logged.add({
          'slot': meal.mealType.db,
          'record_id': logged.length,
          'food_key': _foodCode.hasMatch(item.food.foodKey)
              ? item.food.foodKey
              : null,
          'portion_g': item.portionSizeG,
          'entry_method': meal.entryMethod.db,
          'portion_estimated':
              item.recognitionDetails?.estimated ??
              (meal.entryMethod == EntryMethod.recognition),
          if (validNutrients) 'nutrients': item.nutrients.toJson(),
        });
      }
    }
    final plan = PlanComparisonService.selectPlan(plans ?? [], accountId, day);
    var plansLoaded = plans != null;
    final planned = <Map<String, Object?>>[];
    final rows = {
      for (final row in plan?.mealsFor(day) ?? const <PlannedMeal>[])
        row.plannedMealId: row,
    }.values;
    final linkedSlots = rows
        .where(
          (row) => linkedPlanRows.contains(row.plannedMealId) || row.isLogged,
        )
        .map((row) => row.mealSlot)
        .toSet();
    for (final row in rows) {
      if (planned.length >= 100 || !_validPortion(row.portionSizeG)) {
        plansLoaded = false;
        continue;
      }
      final deadline = DietPlannerService.deadlineOf(row.mealSlot, day);
      final loggedSlot =
          occupiedSlots.contains(row.mealSlot) ||
          linkedSlots.contains(row.mealSlot);
      planned.add({
        'slot': row.mealSlot.db,
        'food_key': _foodCode.hasMatch(row.food.foodKey)
            ? row.food.foodKey
            : null,
        'portion_g': row.portionSizeG,
        'record_id': planned.length,
        // Planned meals store a day and slot. A same-day snack has no saved
        // time or default cutoff, so it remains visible without assuming it
        // will be eaten later.
        'upcoming':
            !loggedSlot &&
            (day.isAfter(today) ||
                (day == today && deadline != null && deadline.isAfter(asOf))),
        'is_logged': loggedSlot,
      });
    }
    return {
      'date': _date(day),
      'logged': logged,
      'planned': planned,
      'logs_loaded': logsLoaded,
      'plans_loaded': plansLoaded,
    };
  }
}
