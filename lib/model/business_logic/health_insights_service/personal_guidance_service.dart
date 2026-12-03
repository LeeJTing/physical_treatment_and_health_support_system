import 'package:physical_treatment_and_health_support_system/core/constants/app_constants.dart';
import 'package:physical_treatment_and_health_support_system/model/entity/personalised_review.dart';
import 'package:physical_treatment_and_health_support_system/shared_client/api_client/api_client.dart';

class PersonalGuidanceService {
  const PersonalGuidanceService(this._api);

  final ApiClient _api;
  static const path = '${AppConstants.healthGuidancePath}/personalised';

  static bool supportsAddress(String url) {
    final uri = Uri.tryParse(url);
    return uri != null && uri.host.isNotEmpty && uri.userInfo.isEmpty && (
      uri.scheme == 'https' ||
      uri.scheme == 'http' && const {'localhost', '127.0.0.1', '::1', '10.0.2.2'}.contains(uri.host)
    );
  }

  Future<PersonalisedReview?> review({
    required String feature,
    required DateTime start,
    required DateTime end,
    required Map<String, Object?> context,
  }) async {
    if (!supportsAddress(_api.baseUrl) || !_api.hasAccessToken) return null;
    String day(DateTime value) => value.toIso8601String().substring(0, 10);
    final first = day(start), last = day(end);
    final response = await _api.post(
      path,
      {
        'feature': feature,
        'analysis_period': {'start_date': first, 'end_date': last},
        'context': context,
      },
      timeout: const Duration(seconds: 30),
    );
    final data = response.dataOrNull;
    if (data == null || data['feature'] != feature) return null;
    try {
      final review = PersonalisedReview.fromJson(data);
      if (day(review.start) != first || day(review.end) != last) return null;
      final projectionDate = review.projection?.day;
      if (projectionDate != null &&
          (projectionDate.isBefore(review.start) || projectionDate.isAfter(review.end) ||
              (context['focus_date'] != null && context['focus_date'] != day(projectionDate)))) {
        return null;
      }
      return review;
    } on FormatException {
      return null;
    } on TypeError {
      return null;
    } on ArgumentError {
      return null;
    }
  }
}
