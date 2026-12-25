import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:flutter/foundation.dart';

/// Non-blocking Firebase App Check initializer (monitoring mode first).
class AppCheckBootstrap {
  AppCheckBootstrap._();

  /// Activates App Check safely without blocking or crashing app startup.
  static Future<void> activateSafely() async {
    try {
      await FirebaseAppCheck.instance.activate(
        providerAndroid: kDebugMode
            ? const AndroidDebugProvider()
            : const AndroidPlayIntegrityProvider(),
        providerApple: kDebugMode
            ? const AppleDebugProvider()
            : const AppleAppAttestWithDeviceCheckFallbackProvider(),
      );
    } catch (error) {
      debugPrint('Firebase App Check activation skipped: $error');
    }
  }
}
