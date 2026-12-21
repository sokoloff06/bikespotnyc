import 'package:bikespotnyc/core/analytics/analytics_service.dart';
import 'package:bikespotnyc/core/config/remote_config_service.dart';
import 'package:bikespotnyc/core/models/parking_spot.dart';
import 'package:bikespotnyc/core/models/rack_type.dart';
import 'package:bikespotnyc/features/att/att_prompt_service.dart';
import 'package:bikespotnyc/features/review_prompt/review_prompt_dialog.dart';
import 'package:bikespotnyc/features/review_prompt/review_prompt_navigation_sink.dart';
import 'package:bikespotnyc/features/review_prompt/review_prompt_observer.dart';
import 'package:bikespotnyc/features/review_prompt/review_prompt_service.dart';
// ignore: deprecated_member_use
import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeRemoteConfigSource implements RemoteConfigSource {
  String attVariant;

  _FakeRemoteConfigSource(this.attVariant);

  @override
  Future<void> initAndFetch({
    required Map<String, Object> defaults,
    required Duration fetchTimeout,
    required Duration minimumFetchInterval,
  }) async {}

  @override
  String? getString(String key) {
    if (key == RemoteConfigService.attPromptVariantKey) return attVariant;
    if (key == RemoteConfigService.reviewPromptVariantKey) {
      return 'after_2_navs';
    }
    return null;
  }
}

class _FakeAttClient implements AttPlatformClient {
  String status = 'notDetermined';
  String resultToReturn = 'authorized';
  int requestCalls = 0;

  @override
  Future<String> getTrackingStatus() async => status;

  @override
  Future<String> requestTrackingAuthorization() async {
    requestCalls++;
    status = resultToReturn;
    return resultToReturn;
  }
}

class _RecordingAnalyticsSink implements AnalyticsSink {
  final List<(String, Map<String, Object>)> events =
      <(String, Map<String, Object>)>[];

  @override
  Future<void> logEvent(String name, Map<String, Object> parameters) async {
    events.add((name, Map<String, Object>.from(parameters)));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  AttPromptService buildService({
    required String variant,
    required _FakeAttClient client,
    required AnalyticsService analytics,
    bool isIOS = true,
  }) {
    final rc = RemoteConfigService(source: _FakeRemoteConfigSource(variant));
    return AttPromptService(
      remoteConfig: rc,
      analytics: analytics,
      platformClient: client,
      prefsProvider: SharedPreferences.getInstance,
      isIOSOverride: isIOS,
      locationSettleDelay: Duration.zero,
      spotTapSettleDelay: Duration.zero,
      resumeSettleDelay: Duration.zero,
    );
  }

  group('AttPromptService timing variants', () {
    test('is a complete no-op on Android', () async {
      final sink = _RecordingAnalyticsSink();
      final analytics = AnalyticsService(sinks: <AnalyticsSink>[sink]);
      final client = _FakeAttClient();
      final service = buildService(
        variant: 'after_location',
        client: client,
        analytics: analytics,
        isIOS: false,
      );

      expect(await service.onLocationFlowCompleted(), isFalse);
      expect(await service.onSpotSelected(), isFalse);
      expect(await service.maybeRequestOnResume(navCount: 2), isFalse);
      expect(client.requestCalls, 0);
      expect(sink.events, isEmpty);
    });

    test('after_location triggers only on location completion and persists once-only guard', () async {
      final sink = _RecordingAnalyticsSink();
      final analytics = AnalyticsService(sinks: <AnalyticsSink>[sink]);
      final client = _FakeAttClient()..resultToReturn = 'authorized';
      final service = buildService(
        variant: 'after_location',
        client: client,
        analytics: analytics,
      );

      expect(await service.onSpotSelected(), isFalse);
      expect(await service.maybeRequestOnResume(navCount: 2), isFalse);
      expect(await service.onLocationFlowCompleted(), isTrue);
      // Wait for unawaited analytics dispatches.
      await Future<void>.delayed(Duration.zero);

      expect(client.requestCalls, 1);
      expect(
        sink.events.map((e) => e.$1).toList(),
        <String>['att_prompt_requested', 'att_prompt_result'],
      );
      expect(sink.events.last.$2['status'], 'authorized');

      // Second attempt (same or fresh instance) does not re-prompt.
      final restarted = buildService(
        variant: 'after_location',
        client: client,
        analytics: analytics,
      );
      expect(await restarted.onLocationFlowCompleted(), isFalse);
      expect(client.requestCalls, 1);
    });

    test('after_first_spot triggers on spot tap and skips when OS status already determined', () async {
      final sink = _RecordingAnalyticsSink();
      final analytics = AnalyticsService(sinks: <AnalyticsSink>[sink]);
      final client = _FakeAttClient()..status = 'denied';
      final service = buildService(
        variant: 'after_first_spot',
        client: client,
        analytics: analytics,
      );

      expect(await service.onLocationFlowCompleted(), isFalse);
      expect(await service.onSpotSelected(), isFalse);
      expect(client.requestCalls, 0);

      client.status = 'notDetermined';
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final fresh = buildService(
        variant: 'after_first_spot',
        client: client,
        analytics: analytics,
      );
      expect(await fresh.onSpotSelected(), isTrue);
      expect(client.requestCalls, 1);
    });

    testWidgets('after_first_nav_resume blocks ReviewPromptDialog stacking on the same resume', (
      WidgetTester tester,
    ) async {
      final sink = _RecordingAnalyticsSink();
      final rc = RemoteConfigService(
        source: _FakeRemoteConfigSource('after_first_nav_resume'),
      );
      final reviewService = ReviewPromptService(
        prefsProvider: SharedPreferences.getInstance,
        remoteConfigSource: SharedRemoteConfigReviewSource(rc),
      );
      final analytics = AnalyticsService(
        sinks: <AnalyticsSink>[
          sink,
          ReviewPromptNavigationSink(reviewService),
        ],
      );
      final client = _FakeAttClient()..resultToReturn = 'denied';
      final attService = AttPromptService(
        remoteConfig: rc,
        analytics: analytics,
        platformClient: client,
        prefsProvider: SharedPreferences.getInstance,
        isIOSOverride: true,
        locationSettleDelay: Duration.zero,
        spotTapSettleDelay: Duration.zero,
        resumeSettleDelay: Duration.zero,
      );

      final navKey = GlobalKey<NavigatorState>();
      var reviewShown = 0;
      final observer = ReviewPromptObserver(
        service: reviewService,
        analytics: analytics,
        navigatorKey: navKey,
        attPromptService: attService,
        dialogPresenter: (_, _, _, {required variant, required navCount}) async {
          reviewShown++;
        },
      );

      await tester.pumpWidget(
        CupertinoApp(
          navigatorKey: navKey,
          navigatorObservers: <NavigatorObserver>[observer],
          home: const CupertinoPageScaffold(child: SizedBox()),
        ),
      );

      const spot = ParkingSpot(
        borough: 'MN',
        siteId: 'MN-1',
        rackType: RackType.uRack,
        latitude: 40.74,
        longitude: -74.00,
      );
      await analytics.logNavigationStarted(spot);
      await analytics.logNavigationStarted(spot);

      // 1st resume triggers ATT, NOT ReviewPromptDialog.
      expect(await observer.maybeShowPrompt(), isFalse);
      expect(client.requestCalls, 1);
      expect(reviewShown, 0);

      // 2nd resume skips ATT (already completed) and allows ReviewPromptDialog.
      expect(await observer.maybeShowPrompt(), isTrue);
      expect(client.requestCalls, 1);
      expect(reviewShown, 1);
      expect(find.byType(ReviewPromptDialog), findsNothing);
    });
  });
}
