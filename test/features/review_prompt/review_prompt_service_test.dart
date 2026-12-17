import 'package:bikespotnyc/core/analytics/analytics_service.dart';
import 'package:bikespotnyc/core/models/parking_spot.dart';
import 'package:bikespotnyc/core/models/rack_type.dart';
import 'package:bikespotnyc/features/review_prompt/review_prompt_navigation_sink.dart';
import 'package:bikespotnyc/features/review_prompt/review_prompt_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeRemoteConfigSource implements ReviewPromptRemoteConfigSource {
  String variant;
  bool shouldThrowOnInit;

  _FakeRemoteConfigSource({
    this.variant = ReviewPromptService.defaultVariant,
    this.shouldThrowOnInit = false,
  });

  int initCallCount = 0;

  @override
  Future<void> initAndFetch() async {
    initCallCount++;
    if (shouldThrowOnInit) {
      throw StateError('offline remote config failure');
    }
  }

  @override
  String getVariant() => variant;
}

class _NoOpAnalyticsSink implements AnalyticsSink {
  @override
  Future<void> logEvent(String name, Map<String, Object> parameters) async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late DateTime currentNow;
  late _FakeRemoteConfigSource remoteConfigSource;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    currentNow = DateTime.utc(2026, 12, 16, 12, 0);
    remoteConfigSource = _FakeRemoteConfigSource();
  });

  ReviewPromptService createService({
    _FakeRemoteConfigSource? configSource,
  }) {
    return ReviewPromptService(
      prefsProvider: SharedPreferences.getInstance,
      remoteConfigSource: configSource ?? remoteConfigSource,
      clock: () => currentNow,
    );
  }

  group('ReviewPromptService eligibility and Remote Config', () {
    test('defaults review_prompt_variant to after_2_navs and tolerates offline init failure', () async {
      final failingSource = _FakeRemoteConfigSource(shouldThrowOnInit: true);
      final service = createService(configSource: failingSource);

      await expectLater(service.initRemoteConfig(), completes);
      expect(failingSource.initCallCount, 1);
      expect(service.activeVariant, ReviewPromptService.after2NavsVariant);
      expect(ReviewPromptService.defaultVariant, 'after_2_navs');
    });

    test('FirebaseReviewPromptRemoteConfigSource returns defaultVariant safely when Firebase is uninitialized', () async {
      final prodSource = FirebaseReviewPromptRemoteConfigSource();
      await expectLater(prodSource.initAndFetch(), completes);
      expect(prodSource.getVariant(), ReviewPromptService.defaultVariant);
    });

    test('suppresses prompt when variant is control or off even after 2 navigations', () async {
      for (final blockedVariant in <String>['control', 'off', 'unexpected']) {
        SharedPreferences.setMockInitialValues(<String, Object>{});
        final source = _FakeRemoteConfigSource(variant: blockedVariant);
        final service = createService(configSource: source);

        await service.recordNavigation();
        await service.recordNavigation();

        expect(
          await service.shouldShowPrompt(),
          isFalse,
          reason: 'Variant "$blockedVariant" should suppress the dialog',
        );
      }
    });

    test('requires at least 2 navigations before showing', () async {
      final service = createService();

      expect(await service.shouldShowPrompt(), isFalse);
      expect(await service.recordNavigation(), 1);
      expect(await service.shouldShowPrompt(), isFalse);
      expect(await service.recordNavigation(), 2);
      expect(await service.shouldShowPrompt(), isTrue);
    });

    test('enforces 90-day cooldown after markShown and re-allows on day 90', () async {
      final service = createService();
      await service.recordNavigation();
      await service.recordNavigation();
      expect(await service.shouldShowPrompt(), isTrue);

      await service.markShown();
      expect(await service.shouldShowPrompt(), isFalse);

      currentNow = currentNow.add(const Duration(days: 89, hours: 23));
      expect(await service.shouldShowPrompt(), isFalse);

      currentNow = currentNow.add(const Duration(hours: 1));
      expect(await service.shouldShowPrompt(), isTrue);
    });

    test('Not now persists 90-day cooldown across fresh service instances', () async {
      final service = createService();
      await service.recordNavigation();
      await service.recordNavigation();
      await service.recordNotNow();

      final restartedService = createService();
      expect(await restartedService.shouldShowPrompt(), isFalse);

      currentNow = currentNow.add(const Duration(days: 90));
      expect(await restartedService.shouldShowPrompt(), isTrue);
    });

    test("Don't ask again persists permanent opt-out across restarts and >365 days", () async {
      final service = createService();
      await service.recordNavigation();
      await service.recordNavigation();
      await service.markOptedOut();

      final restartedService = createService();
      expect(await restartedService.shouldShowPrompt(), isFalse);

      currentNow = currentNow.add(const Duration(days: 400));
      expect(await restartedService.shouldShowPrompt(), isFalse);
    });

    test('enforces annual cap of max 2 prompts within trailing 365 days', () async {
      final service = createService();
      await service.recordNavigation();
      await service.recordNavigation();

      // Show #1 on day 0
      expect(await service.shouldShowPrompt(), isTrue);
      await service.markShown();

      // Show #2 on day 90
      currentNow = currentNow.add(const Duration(days: 90));
      expect(await service.shouldShowPrompt(), isTrue);
      await service.markShown();

      // Day 180 (cooldown passed, but 2 shows within trailing 365 days)
      currentNow = currentNow.add(const Duration(days: 90));
      expect(await service.shouldShowPrompt(), isFalse);

      // Day 364 (still within 365 days of Show #1)
      currentNow = DateTime.utc(2026, 12, 16, 12, 0).add(
        const Duration(days: 364),
      );
      expect(await service.shouldShowPrompt(), isFalse);

      // Day 365 (Show #1 rolled out of trailing 365-day window)
      currentNow = DateTime.utc(2026, 12, 16, 12, 0).add(
        const Duration(days: 365),
      );
      expect(await service.shouldShowPrompt(), isTrue);
    });

    test('in-memory lock prevents concurrent presentation and serializes nav writes', () async {
      final service = createService();
      await Future.wait<int>(<Future<int>>[
        service.recordNavigation(),
        service.recordNavigation(),
        service.recordNavigation(),
      ]);
      expect(await service.getNavCount(), 3);

      expect(service.tryBeginPromptPresentation(), isTrue);
      expect(service.tryBeginPromptPresentation(), isFalse);
      expect(await service.shouldShowPrompt(), isFalse);

      service.endPromptPresentation();
      expect(await service.shouldShowPrompt(), isTrue);
    });
  });

  group('ReviewPromptNavigationSink', () {
    test('increments nav_count strictly on navigation events and ignores others', () async {
      final service = createService();
      final sink = ReviewPromptNavigationSink(service);
      final analytics = AnalyticsService(
        sinks: <AnalyticsSink>[_NoOpAnalyticsSink(), sink],
      );
      const spot = ParkingSpot(
        borough: 'Manhattan',
        siteId: 'MN-101',
        rackType: RackType.uRack,
        latitude: 40.7128,
        longitude: -74.0060,
      );

      await analytics.logParkingDetailsViewed(spot);
      await analytics.logMapFilterChanged(filter: 'corral');
      await analytics.logReviewPromptShown(variant: 'after_2_navs', navCount: 0);
      await analytics.logReviewPromptAction(
        action: 'dismiss',
        variant: 'after_2_navs',
        navCount: 0,
      );
      expect(await service.getNavCount(), 0);

      await analytics.logNavigationStarted(spot);
      expect(await service.getNavCount(), 1);
      expect(await service.shouldShowPrompt(), isFalse);

      await analytics.logNavigationStarted(spot);
      expect(await service.getNavCount(), 2);
      expect(await service.shouldShowPrompt(), isTrue);
    });
  });
}
