import 'package:bikespotnyc/core/analytics/analytics_service.dart';
import 'package:bikespotnyc/core/data/spots_repository.dart';
import 'package:bikespotnyc/features/map/parking_map_screen.dart';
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
  runApp(
    MultiProvider(
      providers: [
        Provider<AnalyticsService>(create: (_) => AnalyticsService()),
        Provider<SpotsRepository>(
          create: (_) => SpotsRepository(),
          dispose: (_, repo) => repo.dispose(),
        ),
      ],
      child: const MyApp(),
    ),
  );
}

/// Root widget configuring the platform-adaptive application shell.
class MyApp extends StatelessWidget {
  /// Accessible high-contrast primary brand color (clears 4.5:1 AA with white).
  static const Color primaryColor = Color(0xFF0056B3);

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
      primaryColor: primaryColor,
    );
  }

  /// Creates [MyApp].
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      return CupertinoApp(
        title: 'NYC Bicycle Parking',
        theme: buildCupertinoTheme(),
        home: const ParkingMapScreen(),
        debugShowCheckedModeBanner: false,
      );
    }

    return MaterialApp(
      title: 'NYC Bicycle Parking',
      theme: buildMaterialTheme(Brightness.light),
      darkTheme: buildMaterialTheme(Brightness.dark),
      home: const ParkingMapScreen(),
      debugShowCheckedModeBanner: false,
    );
  }
}
