import 'package:bikespotnyc/core/analytics/analytics_service.dart';
import 'package:bikespotnyc/core/models/parking_spot.dart';
import 'package:bikespotnyc/core/models/rack_type.dart';
import 'package:bikespotnyc/features/review_prompt/review_prompt_dialog.dart';
import 'package:bikespotnyc/features/review_prompt/review_prompt_navigation_sink.dart';
import 'package:bikespotnyc/features/review_prompt/review_prompt_observer.dart';
import 'package:bikespotnyc/features/review_prompt/review_prompt_service.dart';
import 'package:bikespotnyc/main.dart';
// ignore: deprecated_member_use
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _LoggedEvent {
  final String name;
  final Map<String, Object> parameters;

  const _LoggedEvent(this.name, this.parameters);
}

class _RecordingAnalyticsSink implements AnalyticsSink {
  final List<_LoggedEvent> events = <_LoggedEvent>[];

  @override
  Future<void> logEvent(String name, Map<String, Object> parameters) async {
    events.add(_LoggedEvent(name, Map<String, Object>.from(parameters)));
  }
}

class _FakeRemoteConfigSource implements ReviewPromptRemoteConfigSource {
  String variant = ReviewPromptService.after2NavsVariant;

  @override
  Future<void> initAndFetch() async {}

  @override
  String getVariant() => variant;
}

class _FakeReviewRequester implements ReviewRequester {
  bool available;
  bool throwOnRequest;
  int isAvailableCalls = 0;
  int requestReviewCalls = 0;
  final List<String?> openedStoreIds = <String?>[];

  _FakeReviewRequester({
    this.available = true,
    this.throwOnRequest = false,
  });

  @override
  Future<bool> isAvailable() async {
    isAvailableCalls++;
    return available;
  }

  @override
  Future<void> requestReview() async {
    requestReviewCalls++;
    if (throwOnRequest) {
      throw PlatformException(code: 'review-unavailable');
    }
  }

  @override
  Future<void> openStoreListing({String? appStoreId}) async {
    openedStoreIds.add(appStoreId);
  }
}

class _FakeShareClient implements AppShareClient {
  final List<ShareParams> capturedParams = <ShareParams>[];
  ShareResultStatus statusToReturn;
  bool throwOnShare;

  _FakeShareClient({
    this.statusToReturn = ShareResultStatus.success,
    this.throwOnShare = false,
  });

  @override
  Future<ShareResult> share(ShareParams params) async {
    capturedParams.add(params);
    if (throwOnShare) {
      throw PlatformException(code: 'share-failed');
    }
    return ShareResult('', statusToReturn);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late DateTime currentNow;
  late _FakeRemoteConfigSource remoteConfigSource;
  late _RecordingAnalyticsSink analyticsSink;
  late AnalyticsService analyticsService;
  late ReviewPromptService reviewPromptService;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    currentNow = DateTime.utc(2026, 12, 16, 12, 0);
    remoteConfigSource = _FakeRemoteConfigSource();
    analyticsSink = _RecordingAnalyticsSink();
    reviewPromptService = ReviewPromptService(
      prefsProvider: SharedPreferences.getInstance,
      remoteConfigSource: remoteConfigSource,
      clock: () => currentNow,
    );
    analyticsService = AnalyticsService(
      sinks: <AnalyticsSink>[
        analyticsSink,
        ReviewPromptNavigationSink(reviewPromptService),
      ],
    );
  });

  group('ReviewPromptDialog actions and share payload', () {
    testWidgets('renders non-gated indie copy and Android Rate on Google Play', (
      WidgetTester tester,
    ) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      final fakeReview = _FakeReviewRequester(available: true);
      try {
        await tester.pumpWidget(
          MaterialApp(
            theme: MyApp.buildMaterialTheme(Brightness.light),
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () {
                      ReviewPromptDialog.show(
                        context,
                        reviewPromptService,
                        analyticsService,
                        variant: ReviewPromptService.after2NavsVariant,
                        navCount: 2,
                        reviewRequester: fakeReview,
                      );
                    },
                    child: const Text('Open'),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();

        expect(find.text('Support BikeSpot NYC'), findsOneWidget);
        expect(find.textContaining('individual developer'), findsOneWidget);
        expect(find.textContaining('enjoying'), findsNothing);
        expect(find.text('Rate on Google Play'), findsOneWidget);
        expect(find.text('Share with a Cyclist'), findsOneWidget);
        expect(find.text('Not now'), findsOneWidget);
        expect(find.text("Don't ask again"), findsOneWidget);

        await tester.tap(find.text('Rate on Google Play'));
        await tester.pumpAndSettle();

        expect(fakeReview.isAvailableCalls, 1);
        expect(fakeReview.requestReviewCalls, 1);
        expect(fakeReview.openedStoreIds, isEmpty);
        final actionEvents = analyticsSink.events
            .where((e) => e.name == 'review_prompt_action')
            .toList();
        expect(actionEvents, hasLength(1));
        expect(actionEvents.single.parameters, <String, Object>{
          'action': 'rate',
          'variant': 'after_2_navs',
          'nav_count': 2,
        });
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('iOS Rate on App Store falls back to openStoreListing when unavailable', (
      WidgetTester tester,
    ) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      final fakeReview = _FakeReviewRequester(available: false);
      try {
        await tester.pumpWidget(
          CupertinoApp(
            theme: MyApp.buildCupertinoTheme(Brightness.light),
            home: Builder(
              builder: (context) => CupertinoPageScaffold(
                child: Center(
                  child: CupertinoButton.filled(
                    onPressed: () {
                      ReviewPromptDialog.show(
                        context,
                        reviewPromptService,
                        analyticsService,
                        variant: ReviewPromptService.after2NavsVariant,
                        navCount: 3,
                        reviewRequester: fakeReview,
                      );
                    },
                    child: const Text('Open'),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();

        expect(find.text('Rate on App Store'), findsOneWidget);
        await tester.tap(find.text('Rate on App Store'));
        await tester.pumpAndSettle();

        expect(fakeReview.isAvailableCalls, 1);
        expect(fakeReview.requestReviewCalls, 0);
        expect(fakeReview.openedStoreIds, <String?>['6753570808']);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('handles PlatformException from InAppReview gracefully', (
      WidgetTester tester,
    ) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      final throwingReview = _FakeReviewRequester(
        available: true,
        throwOnRequest: true,
      );
      try {
        await tester.pumpWidget(
          CupertinoApp(
            theme: MyApp.buildCupertinoTheme(Brightness.light),
            home: Builder(
              builder: (context) => CupertinoPageScaffold(
                child: Center(
                  child: CupertinoButton.filled(
                    onPressed: () {
                      ReviewPromptDialog.show(
                        context,
                        reviewPromptService,
                        analyticsService,
                        variant: ReviewPromptService.after2NavsVariant,
                        navCount: 2,
                        reviewRequester: throwingReview,
                      );
                    },
                    child: const Text('Open'),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Rate on App Store'));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(throwingReview.requestReviewCalls, 1);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('Share with a Cyclist includes BOTH App Store and Google Play URLs', (
      WidgetTester tester,
    ) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      final fakeShare = _FakeShareClient();
      try {
        await tester.pumpWidget(
          CupertinoApp(
            theme: MyApp.buildCupertinoTheme(Brightness.light),
            home: Builder(
              builder: (context) => CupertinoPageScaffold(
                child: Center(
                  child: CupertinoButton.filled(
                    onPressed: () {
                      ReviewPromptDialog.show(
                        context,
                        reviewPromptService,
                        analyticsService,
                        variant: ReviewPromptService.after2NavsVariant,
                        navCount: 2,
                        shareClient: fakeShare,
                      );
                    },
                    child: const Text('Open'),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Share with a Cyclist'));
        await tester.pumpAndSettle();

        expect(fakeShare.capturedParams, hasLength(1));
        final shared = fakeShare.capturedParams.single;
        expect(
          shared.text,
          contains('https://apps.apple.com/us/app/id6753570808'),
        );
        expect(
          shared.text,
          contains(
            'https://play.google.com/store/apps/details?id=com.visokolov.bikespotnyc',
          ),
        );
        expect(shared.sharePositionOrigin, isNotNull);

        final shareEvents = analyticsSink.events
            .where((e) => e.name == 'review_prompt_action')
            .toList();
        expect(shareEvents, hasLength(1));
        expect(shareEvents.single.parameters, <String, Object>{
          'action': 'share',
          'variant': 'after_2_navs',
          'nav_count': 2,
        });
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('handles dismissed and throwing share sheet without errors', (
      WidgetTester tester,
    ) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      final dismissedShare = _FakeShareClient(
        statusToReturn: ShareResultStatus.dismissed,
      );
      final throwingShare = _FakeShareClient(throwOnShare: true);
      try {
        for (final client in <AppShareClient>[dismissedShare, throwingShare]) {
          await tester.pumpWidget(
            MaterialApp(
              theme: MyApp.buildMaterialTheme(Brightness.light),
              home: Builder(
                builder: (context) => Scaffold(
                  body: Center(
                    child: ElevatedButton(
                      onPressed: () {
                        ReviewPromptDialog.show(
                          context,
                          reviewPromptService,
                          analyticsService,
                          variant: ReviewPromptService.after2NavsVariant,
                          navCount: 2,
                          shareClient: client,
                        );
                      },
                      child: const Text('Open'),
                    ),
                  ),
                ),
              ),
            ),
          );

          await tester.tap(find.text('Open'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Share with a Cyclist'));
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull);
        }

        expect(dismissedShare.capturedParams, hasLength(1));
        expect(throwingShare.capturedParams, hasLength(1));
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('Not now persists cooldown and Don\'t ask again persists permanent opt-out', (
      WidgetTester tester,
    ) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      try {
        await reviewPromptService.recordNavigation();
        await reviewPromptService.recordNavigation();

        await tester.pumpWidget(
          MaterialApp(
            theme: MyApp.buildMaterialTheme(Brightness.light),
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () {
                      ReviewPromptDialog.show(
                        context,
                        reviewPromptService,
                        analyticsService,
                        variant: ReviewPromptService.after2NavsVariant,
                        navCount: 2,
                      );
                    },
                    child: const Text('Open'),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Not now'));
        await tester.pumpAndSettle();

        expect(await reviewPromptService.shouldShowPrompt(), isFalse);
        expect(
          analyticsSink.events.last.parameters['action'],
          'dismiss',
        );

        // Advance past 90-day cooldown, open again, tap "Don't ask again"
        currentNow = currentNow.add(const Duration(days: 91));
        expect(await reviewPromptService.shouldShowPrompt(), isTrue);

        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();
        await tester.tap(find.text("Don't ask again"));
        await tester.pumpAndSettle();

        expect(
          analyticsSink.events.last.parameters['action'],
          'opt_out',
        );
        currentNow = currentNow.add(const Duration(days: 500));
        expect(await reviewPromptService.shouldShowPrompt(), isFalse);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('barrier dismissal logs dismiss and persists 90-day cooldown', (
      WidgetTester tester,
    ) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      try {
        await reviewPromptService.recordNavigation();
        await reviewPromptService.recordNavigation();

        await tester.pumpWidget(
          MaterialApp(
            theme: MyApp.buildMaterialTheme(Brightness.light),
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () {
                      ReviewPromptDialog.show(
                        context,
                        reviewPromptService,
                        analyticsService,
                        variant: ReviewPromptService.after2NavsVariant,
                        navCount: 2,
                      );
                    },
                    child: const Text('Open'),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();
        expect(find.byType(ReviewPromptDialog), findsOneWidget);

        // Tap outside dialog on modal barrier.
        await tester.tapAt(const Offset(5, 5));
        await tester.pumpAndSettle();

        expect(find.byType(ReviewPromptDialog), findsNothing);
        expect(await reviewPromptService.shouldShowPrompt(), isFalse);
        expect(
          analyticsSink.events.last.parameters['action'],
          'dismiss',
        );
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });
  });

  group('ReviewPromptObserver and MyApp lifecycle integration', () {
    const testSpot = ParkingSpot(
      borough: 'Brooklyn',
      siteId: 'BK-204',
      rackType: RackType.uRack,
      latitude: 40.6782,
      longitude: -73.9442,
    );

    testWidgets('shows prompt via GlobalKey<NavigatorState> on AppLifecycleState.resumed after 2 navigations and blocks duplicate resumes', (
      WidgetTester tester,
    ) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      try {
        await tester.pumpWidget(
          MyApp(
            reviewPromptService: reviewPromptService,
            analyticsService: analyticsService,
            home: const Scaffold(body: Center(child: Text('Home'))),
          ),
        );
        await tester.pumpAndSettle();

        // 1 navigation -> resume should NOT show prompt
        await analyticsService.logNavigationStarted(testSpot);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await tester.pumpAndSettle();
        expect(find.byType(ReviewPromptDialog), findsNothing);

        // 2nd navigation -> still not shown until resumed
        await analyticsService.logNavigationStarted(testSpot);
        expect(find.byType(ReviewPromptDialog), findsNothing);

        // Rapid double-resume triggers only once
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await tester.pumpAndSettle();

        expect(find.byType(ReviewPromptDialog), findsOneWidget);
        expect(find.text('Rate on Google Play'), findsOneWidget);

        final shownEvents = analyticsSink.events
            .where((e) => e.name == 'review_prompt_shown')
            .toList();
        expect(shownEvents, hasLength(1));
        expect(shownEvents.single.parameters, <String, Object>{
          'variant': 'after_2_navs',
          'nav_count': 2,
        });
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('suppresses prompt on iOS resume when Remote Config variant is control', (
      WidgetTester tester,
    ) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      remoteConfigSource.variant = ReviewPromptService.controlVariant;
      try {
        await tester.pumpWidget(
          MyApp(
            reviewPromptService: reviewPromptService,
            analyticsService: analyticsService,
            home: const CupertinoPageScaffold(child: Center(child: Text('Home'))),
          ),
        );
        await tester.pumpAndSettle();

        await analyticsService.logNavigationStarted(testSpot);
        await analyticsService.logNavigationStarted(testSpot);

        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await tester.pumpAndSettle();

        expect(find.byType(ReviewPromptDialog), findsNothing);
        expect(
          analyticsSink.events.where((e) => e.name == 'review_prompt_shown'),
          isEmpty,
        );
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('ReviewPromptObserver handles standalone navigatorKey safely', (
      WidgetTester tester,
    ) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      final navKey = GlobalKey<NavigatorState>();
      final observer = ReviewPromptObserver(
        service: reviewPromptService,
        analytics: analyticsService,
        navigatorKey: navKey,
      );
      try {
        // Before mounting: safely returns false
        expect(await observer.maybeShowPrompt(), isFalse);

        await analyticsService.logNavigationStarted(testSpot);
        await analyticsService.logNavigationStarted(testSpot);

        await tester.pumpWidget(
          CupertinoApp(
            navigatorKey: navKey,
            navigatorObservers: <NavigatorObserver>[observer],
            theme: MyApp.buildCupertinoTheme(Brightness.light),
            home: const CupertinoPageScaffold(child: SizedBox()),
          ),
        );
        await tester.pumpAndSettle();

        WidgetsBinding.instance.addObserver(observer);
        addTearDown(() => WidgetsBinding.instance.removeObserver(observer));

        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await tester.pumpAndSettle();

        expect(find.byType(ReviewPromptDialog), findsOneWidget);
        expect(find.text('Rate on App Store'), findsOneWidget);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });
  });

  group('ReviewPromptDialog accessibility and responsive layout', () {
    testWidgets('meets Android guidelines and text contrast via modal show() in light and dark themes', (
      WidgetTester tester,
    ) async {
      final semanticsHandle = tester.ensureSemantics();
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      try {
        for (final brightness in <Brightness>[
          Brightness.light,
          Brightness.dark,
        ]) {
          await tester.pumpWidget(
            MaterialApp(
              theme: MyApp.buildMaterialTheme(brightness),
              home: Builder(
                builder: (context) => Scaffold(
                  body: Center(
                    child: ElevatedButton(
                      onPressed: () {
                        ReviewPromptDialog.show(
                          context,
                          reviewPromptService,
                          analyticsService,
                          variant: ReviewPromptService.after2NavsVariant,
                          navCount: 2,
                        );
                      },
                      child: const Text('Open'),
                    ),
                  ),
                ),
              ),
            ),
          );

          await tester.tap(find.text('Open'));
          await tester.pumpAndSettle();

          final titleSemantics = tester.getSemantics(
            find.text(ReviewPromptDialog.dialogTitle),
          );
          expect(titleSemantics.flagsCollection.isHeader, isTrue);

          for (final label in <String>[
            'Rate on Google Play',
            'Share with a Cyclist',
            'Not now',
            "Don't ask again",
          ]) {
            expect(
              tester.getSemantics(find.text(label)).flagsCollection.isButton,
              isTrue,
              reason: 'Action "$label" must expose button semantics',
            );
          }

          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
          await expectLater(tester, meetsGuideline(textContrastGuideline));

          // Escape dismisses the modal dialog cleanly and restores focus.
          await tester.sendKeyEvent(LogicalKeyboardKey.escape);
          await tester.pumpAndSettle();
          expect(find.byType(ReviewPromptDialog), findsNothing);
        }
      } finally {
        debugDefaultTargetPlatformOverride = null;
        semanticsHandle.dispose();
      }
    });

    testWidgets('meets iOS guidelines and text contrast via modal show() in light and system dark themes', (
      WidgetTester tester,
    ) async {
      final semanticsHandle = tester.ensureSemantics();
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      try {
        for (final brightness in <Brightness>[
          Brightness.light,
          Brightness.dark,
        ]) {
          tester.platformDispatcher.platformBrightnessTestValue = brightness;
          addTearDown(
            tester.platformDispatcher.clearPlatformBrightnessTestValue,
          );

          await tester.pumpWidget(
            CupertinoApp(
              theme: MyApp.buildCupertinoTheme(),
              home: Builder(
                builder: (context) => CupertinoPageScaffold(
                  child: Center(
                    child: CupertinoButton.filled(
                      onPressed: () {
                        ReviewPromptDialog.show(
                          context,
                          reviewPromptService,
                          analyticsService,
                          variant: ReviewPromptService.after2NavsVariant,
                          navCount: 2,
                        );
                      },
                      child: const Text('Open'),
                    ),
                  ),
                ),
              ),
            ),
          );

          await tester.tap(find.text('Open'));
          await tester.pumpAndSettle();

          final titleSemantics = tester.getSemantics(
            find.text(ReviewPromptDialog.dialogTitle),
          );
          expect(titleSemantics.flagsCollection.isHeader, isTrue);

          for (final label in <String>[
            'Rate on App Store',
            'Share with a Cyclist',
            'Not now',
            "Don't ask again",
          ]) {
            expect(
              tester.getSemantics(find.text(label)).flagsCollection.isButton,
              isTrue,
              reason: 'Action "$label" must expose button semantics',
            );
          }

          await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
          await expectLater(tester, meetsGuideline(textContrastGuideline));

          await tester.tap(find.text('Not now'));
          await tester.pumpAndSettle();
          expect(find.byType(ReviewPromptDialog), findsNothing);
        }
      } finally {
        debugDefaultTargetPlatformOverride = null;
        semanticsHandle.dispose();
      }
    });

    testWidgets('renders without overflow and scrolls to all actions at 2.0x text scale on 320x480 Android', (
      WidgetTester tester,
    ) async {
      final semanticsHandle = tester.ensureSemantics();
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      tester.view.physicalSize = const Size(320, 480);
      tester.view.devicePixelRatio = 1.0;
      tester.view.viewPadding = const FakeViewPadding(top: 24, bottom: 16);
      try {
        await tester.pumpWidget(
          MaterialApp(
            theme: MyApp.buildMaterialTheme(Brightness.dark),
            builder: (context, child) {
              final data = MediaQuery.of(context).copyWith(
                textScaler: const TextScaler.linear(2.0),
              );
              return MediaQuery(data: data, child: child!);
            },
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () {
                      ReviewPromptDialog.show(
                        context,
                        reviewPromptService,
                        analyticsService,
                        variant: ReviewPromptService.after2NavsVariant,
                        navCount: 2,
                      );
                    },
                    child: const Text('Open'),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('Support BikeSpot NYC'), findsOneWidget);
        expect(find.text('Rate on Google Play'), findsOneWidget);
        expect(find.text('Share with a Cyclist'), findsOneWidget);
        expect(find.text('Not now'), findsOneWidget);
        expect(find.text("Don't ask again"), findsOneWidget);

        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));

        await tester.ensureVisible(find.text("Don't ask again"));
        await tester.pumpAndSettle();
        await tester.tap(find.text("Don't ask again"));
        await tester.pumpAndSettle();

        expect(find.byType(ReviewPromptDialog), findsNothing);
        expect(await reviewPromptService.shouldShowPrompt(), isFalse);
      } finally {
        tester.view.reset();
        debugDefaultTargetPlatformOverride = null;
        semanticsHandle.dispose();
      }
    });

    testWidgets('renders without overflow and scrolls to all actions at 2.0x text scale on 320x480 iOS', (
      WidgetTester tester,
    ) async {
      final semanticsHandle = tester.ensureSemantics();
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      tester.view.physicalSize = const Size(320, 480);
      tester.view.devicePixelRatio = 1.0;
      tester.view.viewPadding = const FakeViewPadding(top: 44, bottom: 34);
      try {
        await tester.pumpWidget(
          CupertinoApp(
            theme: MyApp.buildCupertinoTheme(Brightness.dark),
            builder: (context, child) {
              final data = MediaQuery.of(context).copyWith(
                textScaler: const TextScaler.linear(2.0),
              );
              return MediaQuery(data: data, child: child!);
            },
            home: Builder(
              builder: (context) => CupertinoPageScaffold(
                child: Center(
                  child: CupertinoButton.filled(
                    onPressed: () {
                      ReviewPromptDialog.show(
                        context,
                        reviewPromptService,
                        analyticsService,
                        variant: ReviewPromptService.after2NavsVariant,
                        navCount: 2,
                      );
                    },
                    child: const Text('Open'),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('Support BikeSpot NYC'), findsOneWidget);
        expect(find.text('Rate on App Store'), findsOneWidget);
        expect(find.text('Share with a Cyclist'), findsOneWidget);
        expect(find.text('Not now'), findsOneWidget);
        expect(find.text("Don't ask again"), findsOneWidget);

        await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));

        await tester.ensureVisible(find.text("Don't ask again"));
        await tester.pumpAndSettle();
        await tester.tap(find.text("Don't ask again"));
        await tester.pumpAndSettle();

        expect(find.byType(ReviewPromptDialog), findsNothing);
        expect(await reviewPromptService.shouldShowPrompt(), isFalse);
      } finally {
        tester.view.reset();
        debugDefaultTargetPlatformOverride = null;
        semanticsHandle.dispose();
      }
    });
  });
}
