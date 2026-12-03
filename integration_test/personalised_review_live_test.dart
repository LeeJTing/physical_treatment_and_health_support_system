import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:http/io_client.dart';
import 'package:integration_test/integration_test.dart';
import 'package:physical_treatment_and_health_support_system/model/business_logic/health_insights_service/personal_guidance_service.dart';
import 'package:physical_treatment_and_health_support_system/shared_client/api_client/api_client.dart';
import 'package:physical_treatment_and_health_support_system/view/common/personalised_review_panel.dart';
import 'package:provider/provider.dart';

import 'support/health_insights_fixture.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const enabled = bool.fromEnvironment('E2E_TESTING') &&
      bool.fromEnvironment('E2E_LIVE_HEALTH_GUIDANCE');

  for (final feature in ['health', 'diet']) {
    testWidgets('Android renders the live personalised $feature review', (tester) async {
      final fixture = (await tester.runAsync(HealthInsightsFixture.create))!;
      addTearDown(fixture.dispose);
      if (feature == 'diet') {
        await tester.runAsync(fixture.base.vm.load);
      }
      final live = IOClient(HttpClient()..findProxy = (_) => 'DIRECT');
      addTearDown(live.close);
      Map<String, dynamic>? result;
      int? status;
      String stage = 'awaiting snapshot';
      final api = ApiClient(
        baseUrl: 'http://127.0.0.1:8170',
        tokenProvider: () => 'dev-token',
        httpClient: MockClient((request) async {
          if (request.url.path != PersonalGuidanceService.path) {
            return http.Response('{}', 503);
          }
          stage = 'validating test snapshot';
          expect(request.url.origin, 'http://127.0.0.1:8170');
          final payload = jsonDecode(request.body) as Map<String, dynamic>;
          expect(payload['feature'], feature);
          expect(request.body, isNot(contains(fixture.base.account)));
          stage = 'sending to USB loopback';
          final response = await live.post(request.url,
              headers: {'Authorization': 'Bearer dev-token', 'Content-Type': 'application/json'},
              body: request.bodyBytes).catchError((Object error) {
            stage = 'transport error: $error';
            throw error;
          });
          status = response.statusCode;
          result = jsonDecode(response.body) as Map<String, dynamic>;
          return response;
        }),
      );
      final loaded = await tester.runAsync(() async => feature == 'health'
          ? await fixture.vm.personalisedReview(api)
          : await fixture.base.vm.personalisedReview(api));
      expect(status, 200, reason: stage);
      expect(loaded, isNotNull, reason: 'The fixture response must decode.');
      await tester.pumpWidget(Provider<ApiClient>.value(
        value: api,
        child: feature == 'health' ? fixture.app(tab: 1) : fixture.base.app,
      ));
      await tester.pump();
      final list = feature == 'health'
          ? find.byKey(const ValueKey('weekly-insights-list'))
          : find.byKey(const PageStorageKey('diet-weekly-review'));
      final scrollable = find.descendant(of: list, matching: find.byType(Scrollable)).first;
      final panel = find.byType(PersonalisedReviewPanel);
      await tester.scrollUntilVisible(panel, 190, scrollable: scrollable);
      final limit = DateTime.now().add(const Duration(seconds: 45));
      while (result == null && DateTime.now().isBefore(limit)) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(status, 200, reason: 'Expected a structured review for the fixture.');
      final review = result!;
      expect(review['feature'], feature);
      final insights = review['insights'] as List;
      expect(insights, isNotEmpty);
      expect(insights.first['supporting_data'], isNotEmpty);
      if (review['source'] == 'ai') {
        expect(review['selection_confidence'], greaterThanOrEqualTo(0.80));
      } else {
        expect(review['source'], 'rules');
        expect(review['selection_confidence'], isNull);
      }
      await tester.pumpAndSettle();
      final card = find.descendant(of: panel, matching: find.text(insights.first['title'] as String));
      expect(card, findsOneWidget);
      if (feature == 'diet') {
        expect(review['projection']['logged'], isNotEmpty);
        expect(find.descendant(of: panel, matching: find.text('Projected daily intake')), findsOneWidget);
      }
      await Scrollable.ensureVisible(tester.element(card), alignment: 0.12);
      await binding.convertFlutterSurfaceToImage();
      await tester.pumpAndSettle();
      final name = 'personalised-$feature-review';
      final png = await binding.takeScreenshot(name);
      await File('${Directory.systemTemp.path}/$name.png').writeAsBytes(png);
      debugPrint('$feature review: ${review['source']}, ${insights.length} grounded insights.');
      expect(tester.takeException(), isNull);
    }, skip: !enabled);
  }
}
