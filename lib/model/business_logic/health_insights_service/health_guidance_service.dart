import 'package:physical_treatment_and_health_support_system/core/constants/app_constants.dart';
import 'package:physical_treatment_and_health_support_system/model/entity/diet_food_guidance.dart';
import 'package:physical_treatment_and_health_support_system/model/entity/report_explanation.dart';
import 'package:physical_treatment_and_health_support_system/shared_client/api_client/api_client.dart';

class HealthGuidanceService {
  const HealthGuidanceService(this._api);

  final ApiClient _api;

  Future<List<String>?> explain(ReportGuidanceTopic topic) async {
    final response = await _api.post(AppConstants.healthGuidancePath, {
      'topic': topic.apiValue,
    }, timeout: const Duration(seconds: 30));
    final data = response.dataOrNull;
    final steps = data?['steps'];
    final confidence = data?['selection_confidence'];
    if (data?['topic'] != topic.apiValue ||
        !_validConfidence(confidence) ||
        steps is! List ||
        steps.length != 3 ||
        !steps.every(
          (step) =>
              step is String && step.trim().isNotEmpty && step.length <= 300,
        )) {
      return null;
    }
    return List<String>.from(steps);
  }

  Future<List<DietGuidanceChoice>?> suggestFoods(
    List<DietGuidanceChoice> choices,
  ) async {
    final response = await _api.post(
      '${AppConstants.healthGuidancePath}/diet',
      {
        'choices': [
          for (final choice in choices)
            {
              'kind': choice.action.kind.name,
              'focus': choice.action.focus.name,
              'days': choice.dates.length,
            },
        ],
      },
      timeout: const Duration(seconds: 30),
    );
    final data = response.dataOrNull;
    final indices = data?['selected_indices'];
    final groups = choices.map((choice) => choice.isMore).toSet();
    if (!_validConfidence(data?['selection_confidence']) ||
        indices is! List ||
        indices.length != groups.length ||
        indices.toSet().length != indices.length ||
        !indices.every((i) => i is int && i >= 0 && i < choices.length)) {
      return null;
    }
    final selected = [for (final i in indices.cast<int>()) choices[i]];
    if (selected.map((choice) => choice.isMore).toSet().length !=
        groups.length) {
      return null;
    }
    return selected;
  }

  bool _validConfidence(Object? confidence) =>
      confidence is num &&
      confidence.isFinite &&
      confidence >= 0.80 &&
      confidence <= 1;
}

/// A report's requests share one queue and are reused while its records are open.
class GuidanceSession {
  final _steps = <ReportGuidanceTopic, Future<List<String>?>>{};
  final _foods = <DateTime?, Future<List<DietGuidanceChoice>?>>{};
  final _accepted = <ReportGuidanceTopic, List<String>>{};
  Future<void>? _tail;
  bool _closed = false;

  Map<ReportGuidanceTopic, List<String>> get acceptedSteps =>
      Map.unmodifiable(_accepted);

  Future<T?> _enqueue<T>(Future<T?> Function() request) {
    final next = (_tail ?? Future.value()).then((_) async {
      if (_closed) return null;
      try {
        final result = await request();
        return _closed ? null : result;
      } catch (_) {
        return null;
      }
    });
    _tail = next.then((_) {});
    return next;
  }

  Future<List<String>?>? explain(ApiClient? api, ReportGuidanceTopic? topic) {
    if (api == null || topic == null || _closed) return null;
    return _steps.putIfAbsent(topic, () async {
      final result = await _enqueue(
        () => HealthGuidanceService(api).explain(topic),
      );
      if (result != null && !_closed) {
        _accepted[topic] = List.unmodifiable(result);
      }
      return result;
    });
  }

  Future<List<DietGuidanceChoice>?>? suggestFoods(
    ApiClient? api,
    DateTime? selectedDay,
    List<DietGuidanceChoice> choices,
  ) {
    if (api == null || choices.isEmpty || _closed) return null;
    return _foods.putIfAbsent(
      selectedDay,
      () => _enqueue(() => HealthGuidanceService(api).suggestFoods(choices)),
    );
  }

  void close() => _closed = true;
}
