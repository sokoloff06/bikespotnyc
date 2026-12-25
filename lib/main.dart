import 'dart:async';

import 'package:bikespotnyc/core/analytics/analytics_service.dart';
import 'package:bikespotnyc/core/config/remote_config_service.dart';
import 'package:bikespotnyc/core/data/secure_spots_repository.dart';
import 'package:bikespotnyc/core/data/spots_repository.dart';
import 'package:bikespotnyc/features/att/att_prompt_service.dart';
import 'package:bikespotnyc/features/crowd_reports/app_check_bootstrap.dart';
import 'package:bikespotnyc/features/crowd_reports/crowd_report_service.dart';
import 'package:bikespotnyc/features/crowd_reports/nyc_311_tickets_repository.dart';
import 'package:bikespotnyc/features/map/parking_map_screen.dart';
import 'package:bikespotnyc/features/review_prompt/review_prompt_navigation_sink.dart';
import 'package:bikespotnyc/features/review_prompt/review_prompt_observer.dart';
import 'package:bikespotnyc/features/review_prompt/review_prompt_service.dart';
import 'package:bikespotnyc/features/saved_spots/saved_spots_repository.dart';
import 'package:bikespotnyc/features/search/destination_search_service.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
// ignore: deprecated_member_use
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'firebase_options.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (Firebase.apps.isEmpty) {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    // Pass all uncaught "fatal" errors from the framework to Crashlytics.
    FlutterError.onError = FirebaseCrashlytics.instance.recordFlutterFatalError;
    // Pass all uncaught asynchronous errors that aren't handled by the Flutter framework to Crashlytics.
    PlatformDispatcher.instance.onError = (error, stack) {
      FirebaseCrashlytics.instance.recordError(error, stack, fatal: true);
      return true;
    };
  } else {
    debugPrint('Second main() run');
  }

  final remoteConfigService = RemoteConfigService();
  final reviewPromptService = ReviewPromptService(
    remoteConfigSource: SharedRemoteConfigReviewSource(remoteConfigService),
  );
  final analyticsService = AnalyticsService(
    sinks: <AnalyticsSink>[
      FirebaseAnalyticsSink(),
      ReviewPromptNavigationSink(reviewPromptService),
    ],
  );
  final attPromptService = AttPromptService(
    remoteConfig: remoteConfigService,
    analytics: analyticsService,
  );
  final spotsRepository = SpotsRepository();
  final secureSpotsRepository = SecureSpotsRepository();
  final savedSpotsRepository = SavedSpotsRepository();
  final destinationSearchService = DestinationSearchService(
    spotsRepository: spotsRepository,
  );
  final crowdReportService = CrowdReportService(analytics: analyticsService);
  final nyc311TicketsRepository = Nyc311TicketsRepository();

  unawaited(AppCheckBootstrap.activateSafely());
  unawaited(savedSpotsRepository.load());
  unawaited(nyc311TicketsRepository.loadCachedTickets());
  unawaited(
    remoteConfigService.initAndFetch().then((_) {
      return analyticsService.syncExperimentUserProperties(
        reviewVariant: remoteConfigService.reviewPromptVariant,
        attVariant: remoteConfigService.attPromptVariant,
      );
    }),
  );

  runApp(
    MultiProvider(
      providers: [
        Provider<RemoteConfigService>.value(value: remoteConfigService),
        Provider<ReviewPromptService>.value(value: reviewPromptService),
        Provider<AnalyticsService>.value(value: analyticsService),
        Provider<AttPromptService>.value(value: attPromptService),
        Provider<SpotsRepository>(
          create: (_) => spotsRepository,
          dispose: (_, repo) => repo.dispose(),
        ),
        Provider<SecureSpotsRepository>(
          create: (_) => secureSpotsRepository,
          dispose: (_, repo) => repo.dispose(),
        ),
        ChangeNotifierProvider<SavedSpotsRepository>.value(
          value: savedSpotsRepository,
        ),
        Provider<DestinationSearchService>.value(
          value: destinationSearchService,
        ),
        Provider<CrowdReportService>.value(value: crowdReportService),
        Provider<Nyc311TicketsRepository>.value(
          value: nyc311TicketsRepository,
        ),
      ],
      child: const MyApp(),
    ),
  );
}

/// Root widget configuring the platform-adaptive application shell.
class MyApp extends StatefulWidget {
  /// Accessible high-contrast primary brand color (clears 4.5:1 AA with white).
  static const Color primaryColor = Color(0xFF0056B3);

  /// Accessible dark-mode Cupertino primary brand color (clears 4.5:1 AA on dark).
  static const Color darkPrimaryColor = Color(0xFF8CC4FF);

  /// Accessible dark-mode Cupertino contrasting foreground color on [darkPrimaryColor].
  static const Color darkPrimaryContrastingColor = Color(0xFF002B5B);

  /// Optional [ReviewPromptService] override for testing.
  final ReviewPromptService? reviewPromptService;

  /// Optional [AnalyticsService] override for testing.
  final AnalyticsService? analyticsService;

  /// Optional [AttPromptService] override for testing.
  final AttPromptService? attPromptService;

  /// Optional root home widget override for testing without platform map views.
  final Widget? home;

  /// Builds the Material theme for the given [brightness].
  static ThemeData buildMaterialTheme(Brightness brightness) {
    return ThemeData(
      colorScheme: ColorScheme.fromSeed(
        seedColor: primaryColor,
        brightness: brightness,
      ),
    );
  }

  /// Builds the Cupertino theme for the optional [brightness].
  static CupertinoThemeData buildCupertinoTheme([Brightness? brightness]) {
    return CupertinoThemeData(
      brightness: brightness,
      primaryColor: const CupertinoDynamicColor.withBrightness(
        color: primaryColor,
        darkColor: darkPrimaryColor,
      ),
      primaryContrastingColor: const CupertinoDynamicColor.withBrightness(
        color: CupertinoColors.white,
        darkColor: darkPrimaryContrastingColor,
      ),
    );
  }

  /// Creates [MyApp].
  const MyApp({
    super.key,
    this.reviewPromptService,
    this.analyticsService,
    this.attPromptService,
    this.home,
  });

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();
  late final ReviewPromptObserver _reviewPromptObserver;

  @override
  void initState() {
    super.initState();
    final reviewPromptService = _resolveReviewPromptService();
    final analyticsService = _resolveAnalyticsService();
    final attPromptService = _resolveAttPromptService();
    _reviewPromptObserver = ReviewPromptObserver(
      service: reviewPromptService,
      analytics: analyticsService,
      navigatorKey: _navigatorKey,
      attPromptService: attPromptService,
    );
    WidgetsBinding.instance.addObserver(_reviewPromptObserver);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(_reviewPromptObserver);
    super.dispose();
  }

  ReviewPromptService _resolveReviewPromptService() {
    final injected = widget.reviewPromptService;
    if (injected != null) {
      return injected;
    }
    try {
      return context.read<ReviewPromptService>();
    } on ProviderNotFoundException {
      return ReviewPromptService();
    }
  }

  AnalyticsService _resolveAnalyticsService() {
    final injected = widget.analyticsService;
    if (injected != null) {
      return injected;
    }
    try {
      return context.read<AnalyticsService>();
    } on ProviderNotFoundException {
      return AnalyticsService();
    }
  }

  AttPromptService? _resolveAttPromptService() {
    final injected = widget.attPromptService;
    if (injected != null) {
      return injected;
    }
    try {
      return context.read<AttPromptService>();
    } on ProviderNotFoundException {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final rootHome = widget.home ?? const ParkingMapScreen();

    if (defaultTargetPlatform == TargetPlatform.iOS) {
      return CupertinoApp(
        title: 'NYC Bicycle Parking',
        navigatorKey: _navigatorKey,
        navigatorObservers: <NavigatorObserver>[_reviewPromptObserver],
        theme: MyApp.buildCupertinoTheme(),
        home: rootHome,
        debugShowCheckedModeBanner: false,
      );
    }

    return MaterialApp(
      title: 'NYC Bicycle Parking',
      navigatorKey: _navigatorKey,
      navigatorObservers: <NavigatorObserver>[_reviewPromptObserver],
      theme: MyApp.buildMaterialTheme(Brightness.light),
      darkTheme: MyApp.buildMaterialTheme(Brightness.dark),
      home: rootHome,
      debugShowCheckedModeBanner: false,
    );
  }
}
