import 'dart:async';

import 'package:bikespotnyc/core/analytics/analytics_service.dart';
import 'package:bikespotnyc/core/config/remote_config_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Abstraction over native iOS `ATTrackingManager` calls for unit testing.
abstract interface class AttPlatformClient {
  /// Returns `'notDetermined'`, `'restricted'`, `'denied'`, or `'authorized'`.
  Future<String> getTrackingStatus();

  /// Requests OS tracking authorization and returns the resolved status string.
  Future<String> requestTrackingAuthorization();
}

/// Production [AttPlatformClient] backed by BikeSpotNYC's first-party Swift
/// `MethodChannel` (`com.visokolov.bikespotnyc/att`) in `AppDelegate.swift`.
class MethodChannelAttPlatformClient implements AttPlatformClient {
  /// Channel name shared with `ios/Runner/AppDelegate.swift`.
  static const String channelName = 'com.visokolov.bikespotnyc/att';

  /// Creates a [MethodChannelAttPlatformClient].
  const MethodChannelAttPlatformClient({
    MethodChannel channel = const MethodChannel(channelName),
  }) : _channel = channel;

  final MethodChannel _channel;

  @override
  Future<String> getTrackingStatus() async {
    try {
      final status = await _channel.invokeMethod<String>('getTrackingStatus');
      return _normalizeStatus(status);
    } on PlatformException {
      return 'notDetermined';
    } on MissingPluginException {
      return 'notDetermined';
    }
  }

  @override
  Future<String> requestTrackingAuthorization() async {
    try {
      final status = await _channel.invokeMethod<String>(
        'requestTrackingAuthorization',
      );
      return _normalizeStatus(status);
    } on PlatformException {
      return 'notDetermined';
    } on MissingPluginException {
      return 'notDetermined';
    }
  }

  static String _normalizeStatus(String? raw) {
    switch (raw) {
      case 'authorized':
      case 'denied':
      case 'restricted':
      case 'notDetermined':
        return raw!;
      default:
        return 'notDetermined';
    }
  }
}

/// Coordinates the Remote Config–gated iOS App Tracking Transparency timing
/// experiment (`after_location` vs `after_first_spot` vs
/// `after_first_nav_resume`) while preventing dialog stacking with the review
/// prompt.
class AttPromptService {
  /// `SharedPreferences` flag preventing repeat prompt attempts after the OS
  /// prompt has already been resolved or requested in this app install.
  static const String completedPrefsKey = 'att_prompt_completed_v1';

  /// Creates an [AttPromptService].
  AttPromptService({
    required RemoteConfigService remoteConfig,
    required AnalyticsService analytics,
    AttPlatformClient? platformClient,
    Future<SharedPreferences> Function()? prefsProvider,
    bool? isIOSOverride,
    Duration locationSettleDelay = const Duration(milliseconds: 600),
    Duration spotTapSettleDelay = const Duration(milliseconds: 800),
    Duration resumeSettleDelay = const Duration(milliseconds: 350),
  }) : _remoteConfig = remoteConfig,
       _analytics = analytics,
       _platformClient = platformClient ?? const MethodChannelAttPlatformClient(),
       _prefsProvider = prefsProvider ?? SharedPreferences.getInstance,
       _isIOSOverride = isIOSOverride,
       _locationSettleDelay = locationSettleDelay,
       _spotTapSettleDelay = spotTapSettleDelay,
       _resumeSettleDelay = resumeSettleDelay;

  final RemoteConfigService _remoteConfig;
  final AnalyticsService _analytics;
  final AttPlatformClient _platformClient;
  final Future<SharedPreferences> Function() _prefsProvider;
  final bool? _isIOSOverride;
  final Duration _locationSettleDelay;
  final Duration _spotTapSettleDelay;
  final Duration _resumeSettleDelay;

  bool _isRequestInFlight = false;
  bool _hasCompletedInMemory = false;

  bool get _isIOS => _isIOSOverride ?? (defaultTargetPlatform == TargetPlatform.iOS);

  /// Active timing variant (`after_location` | `after_first_spot` |
  /// `after_first_nav_resume`).
  String get activeVariant => _remoteConfig.attPromptVariant;

  /// Called when the foreground Location permission flow finishes.
  Future<bool> onLocationFlowCompleted() {
    if (activeVariant != RemoteConfigService.attAfterLocationVariant) {
      return Future<bool>.value(false);
    }
    return _maybeRequest(
      trigger: 'location_completed',
      settleDelay: _locationSettleDelay,
    );
  }

  /// Called when the user taps a parking spot pin on the map.
  Future<bool> onSpotSelected() {
    if (activeVariant != RemoteConfigService.attAfterFirstSpotVariant) {
      return Future<bool>.value(false);
    }
    return _maybeRequest(
      trigger: 'first_spot_tap',
      settleDelay: _spotTapSettleDelay,
    );
  }

  /// Called on `AppLifecycleState.resumed` before presenting the review prompt.
  ///
  /// Returns `true` when ATT was requested in this resume cycle so callers skip
  /// presenting another modal in the same transition.
  Future<bool> maybeRequestOnResume({required int navCount}) {
    if (activeVariant != RemoteConfigService.attAfterFirstNavResumeVariant) {
      return Future<bool>.value(false);
    }
    if (navCount < 1) {
      return Future<bool>.value(false);
    }
    return _maybeRequest(
      trigger: 'first_nav_resume',
      settleDelay: _resumeSettleDelay,
    );
  }

  Future<bool> _maybeRequest({
    required String trigger,
    required Duration settleDelay,
  }) async {
    if (!_isIOS || _isRequestInFlight || _hasCompletedInMemory) {
      return false;
    }

    _isRequestInFlight = true;
    try {
      final prefs = await _prefsProvider();
      if (prefs.getBool(completedPrefsKey) ?? false) {
        _hasCompletedInMemory = true;
        return false;
      }

      if (settleDelay > Duration.zero) {
        await Future<void>.delayed(settleDelay);
      }

      final initialStatus = await _platformClient.getTrackingStatus();
      if (initialStatus != 'notDetermined') {
        _hasCompletedInMemory = true;
        await prefs.setBool(completedPrefsKey, true);
        return false;
      }

      final variant = activeVariant;
      unawaited(
        _analytics.logAttPromptRequested(variant: variant, trigger: trigger),
      );

      final resultStatus = await _platformClient.requestTrackingAuthorization();
      if (resultStatus != 'notDetermined') {
        _hasCompletedInMemory = true;
        await prefs.setBool(completedPrefsKey, true);
      }
      unawaited(
        _analytics.logAttPromptResult(
          variant: variant,
          trigger: trigger,
          status: resultStatus,
        ),
      );
      return true;
    } catch (error) {
      debugPrint('ATT prompt request skipped: $error');
      return false;
    } finally {
      _isRequestInFlight = false;
    }
  }
}
