import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:flutter/foundation.dart';

/// Abstraction over Remote Config initialization and reads for testability.
abstract interface class RemoteConfigSource {
  /// Configures unified settings/defaults, activates cached values, and performs
  /// a bounded non-blocking fetch and activate.
  Future<void> initAndFetch({
    required Map<String, Object> defaults,
    required Duration fetchTimeout,
    required Duration minimumFetchInterval,
  });

  /// Returns the active string value for [key], or `null` when unavailable.
  String? getString(String key);
}

/// Production [RemoteConfigSource] backed by [FirebaseRemoteConfig].
class FirebaseRemoteConfigSource implements RemoteConfigSource {
  /// Creates a [FirebaseRemoteConfigSource].
  FirebaseRemoteConfigSource({
    FirebaseRemoteConfig Function()? remoteConfigProvider,
  }) : _remoteConfigProvider = remoteConfigProvider;

  final FirebaseRemoteConfig Function()? _remoteConfigProvider;

  FirebaseRemoteConfig? _resolveRemoteConfig() {
    if (_remoteConfigProvider == null && Firebase.apps.isEmpty) {
      return null;
    }
    return (_remoteConfigProvider ?? () => FirebaseRemoteConfig.instance)();
  }

  @override
  Future<void> initAndFetch({
    required Map<String, Object> defaults,
    required Duration fetchTimeout,
    required Duration minimumFetchInterval,
  }) async {
    try {
      final remoteConfig = _resolveRemoteConfig();
      if (remoteConfig == null) {
        return;
      }
      await remoteConfig
          .setConfigSettings(
            RemoteConfigSettings(
              fetchTimeout: fetchTimeout,
              minimumFetchInterval: minimumFetchInterval,
            ),
          )
          .timeout(fetchTimeout);
      await remoteConfig.setDefaults(defaults).timeout(fetchTimeout);
      // Apply any previously fetched server values immediately while offline or
      // before the network request completes.
      try {
        await remoteConfig.activate().timeout(fetchTimeout);
      } catch (error) {
        debugPrint('Remote Config cached activate skipped: $error');
      }
      await remoteConfig.fetchAndActivate().timeout(fetchTimeout);
    } catch (error) {
      debugPrint('Remote Config init/fetch skipped: $error');
    }
  }

  @override
  String? getString(String key) {
    try {
      final remoteConfig = _resolveRemoteConfig();
      if (remoteConfig == null) {
        return null;
      }
      final value = remoteConfig.getString(key).trim();
      return value.isEmpty ? null : value;
    } catch (_) {
      return null;
    }
  }
}

/// Centralized Remote Config manager holding unified defaults for all
/// BikeSpotNYC experiments so independent features never overwrite each other's
/// default map.
class RemoteConfigService {
  /// Parameter controlling the indie review & share prompt experiment.
  static const String reviewPromptVariantKey = 'review_prompt_variant';

  /// Default treatment variant for the review & share prompt.
  static const String defaultReviewPromptVariant = 'after_2_navs';

  /// Parameter controlling the iOS ATT prompt timing experiment.
  static const String attPromptVariantKey = 'att_prompt_variant';

  /// Default ATT timing variant (prompts after the location permission dialog).
  static const String defaultAttPromptVariant = 'after_location';

  /// Allowed values for [attPromptVariantKey].
  static const String attAfterLocationVariant = 'after_location';
  static const String attAfterFirstSpotVariant = 'after_first_spot';
  static const String attAfterFirstNavResumeVariant = 'after_first_nav_resume';

  /// Bounded timeout for Remote Config initialization and network fetches.
  static const Duration fetchTimeout = Duration(seconds: 5);

  /// Minimum interval between Remote Config network fetches.
  static const Duration releaseMinimumFetchInterval = Duration(hours: 1);

  /// Unified compiled in-app defaults across all experiments.
  static const Map<String, Object> unifiedDefaults = <String, Object>{
    reviewPromptVariantKey: defaultReviewPromptVariant,
    attPromptVariantKey: defaultAttPromptVariant,
  };

  final RemoteConfigSource _source;
  final Duration _minimumFetchInterval;
  Future<void>? _initFuture;

  /// Creates a [RemoteConfigService].
  RemoteConfigService({
    RemoteConfigSource? source,
    Duration? minimumFetchInterval,
  }) : _source = source ?? FirebaseRemoteConfigSource(),
       _minimumFetchInterval =
           minimumFetchInterval ??
           (kDebugMode ? Duration.zero : releaseMinimumFetchInterval);

  /// Initializes unified defaults, activates cached values, and fetches updates
  /// without throwing. Subsequent calls share the initial [Future].
  Future<void> initAndFetch() {
    return _initFuture ??= _source
        .initAndFetch(
          defaults: unifiedDefaults,
          fetchTimeout: fetchTimeout,
          minimumFetchInterval: _minimumFetchInterval,
        )
        .catchError((Object error) {
          debugPrint('RemoteConfigService init failed gracefully: $error');
        });
  }

  /// Reads the active string value for [key], falling back to [fallback].
  String getString(String key, {required String fallback}) {
    final value = _source.getString(key)?.trim();
    if (value == null || value.isEmpty) {
      return fallback;
    }
    return value;
  }

  /// Active value for `review_prompt_variant`.
  String get reviewPromptVariant =>
      getString(reviewPromptVariantKey, fallback: defaultReviewPromptVariant);

  /// Active value for `att_prompt_variant` (normalized to supported variants).
  String get attPromptVariant {
    final raw = getString(
      attPromptVariantKey,
      fallback: defaultAttPromptVariant,
    );
    switch (raw) {
      case attAfterLocationVariant:
      case attAfterFirstSpotVariant:
      case attAfterFirstNavResumeVariant:
        return raw;
      default:
        return defaultAttPromptVariant;
    }
  }
}
