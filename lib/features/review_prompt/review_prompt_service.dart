import 'dart:async';

import 'package:bikespotnyc/core/config/remote_config_service.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Adapter delegating [ReviewPromptRemoteConfigSource] to the shared
/// [RemoteConfigService] so all experiments share a single defaults map.
class SharedRemoteConfigReviewSource
    implements ReviewPromptRemoteConfigSource {
  /// Creates a [SharedRemoteConfigReviewSource].
  const SharedRemoteConfigReviewSource(this._remoteConfigService);

  final RemoteConfigService _remoteConfigService;

  @override
  Future<void> initAndFetch() => _remoteConfigService.initAndFetch();

  @override
  String getVariant() => _remoteConfigService.reviewPromptVariant;
}

/// Abstraction over Remote Config initialization and reads for testability.
abstract interface class ReviewPromptRemoteConfigSource {
  /// Configures defaults/settings and performs a bounded non-blocking fetch.
  Future<void> initAndFetch();

  /// Returns the active value for [ReviewPromptService.remoteConfigVariantKey].
  String getVariant();
}

/// Production [ReviewPromptRemoteConfigSource] backed by [FirebaseRemoteConfig].
class FirebaseReviewPromptRemoteConfigSource
    implements ReviewPromptRemoteConfigSource {
  /// Creates a [FirebaseReviewPromptRemoteConfigSource].
  ///
  /// When [remoteConfigProvider] is omitted, [FirebaseRemoteConfig.instance] is
  /// resolved lazily only when Firebase has been initialized.
  FirebaseReviewPromptRemoteConfigSource({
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
  Future<void> initAndFetch() async {
    try {
      final remoteConfig = _resolveRemoteConfig();
      if (remoteConfig == null) {
        return;
      }
      await remoteConfig
          .setConfigSettings(
            RemoteConfigSettings(
              fetchTimeout: ReviewPromptService.remoteConfigFetchTimeout,
              minimumFetchInterval:
                  ReviewPromptService.remoteConfigMinimumFetchInterval,
            ),
          )
          .timeout(ReviewPromptService.remoteConfigFetchTimeout);
      await remoteConfig
          .setDefaults(<String, dynamic>{
            ReviewPromptService.remoteConfigVariantKey:
                ReviewPromptService.defaultVariant,
          })
          .timeout(ReviewPromptService.remoteConfigFetchTimeout);
      await remoteConfig
          .fetchAndActivate()
          .timeout(ReviewPromptService.remoteConfigFetchTimeout);
    } catch (error) {
      debugPrint('ReviewPrompt Remote Config init/fetch skipped: $error');
    }
  }

  @override
  String getVariant() {
    try {
      final remoteConfig = _resolveRemoteConfig();
      if (remoteConfig == null) {
        return ReviewPromptService.defaultVariant;
      }
      final value = remoteConfig
          .getString(ReviewPromptService.remoteConfigVariantKey)
          .trim();
      return value.isEmpty ? ReviewPromptService.defaultVariant : value;
    } catch (_) {
      return ReviewPromptService.defaultVariant;
    }
  }
}

/// Snapshot of prompt eligibility and experiment context for telemetry.
class ReviewPromptEligibility {
  /// Whether the prompt is currently eligible to be shown.
  final bool shouldShow;

  /// Active `review_prompt_variant` value.
  final String variant;

  /// Persisted navigation count at evaluation time.
  final int navCount;

  /// Creates a [ReviewPromptEligibility] snapshot.
  const ReviewPromptEligibility({
    required this.shouldShow,
    required this.variant,
    required this.navCount,
  });
}

/// Manages eligibility, Remote Config A/B state, cooldowns, and opt-out persistence
/// for the non-gated indie developer review & share prompt.
class ReviewPromptService {
  /// Remote Config parameter controlling the review prompt experiment.
  static const String remoteConfigVariantKey = 'review_prompt_variant';

  /// Treatment variant enabling the prompt after 2 navigations.
  static const String after2NavsVariant = 'after_2_navs';

  /// Control variant suppressing the prompt.
  static const String controlVariant = 'control';

  /// Legacy control/off variant suppressing the prompt.
  static const String offVariant = 'off';

  /// Compiled in-app default variant when Remote Config is offline or unset.
  static const String defaultVariant = after2NavsVariant;

  /// Bounded timeout for Remote Config initialization and fetch.
  static const Duration remoteConfigFetchTimeout = Duration(seconds: 3);

  /// Minimum interval between Remote Config network fetches.
  static const Duration remoteConfigMinimumFetchInterval = Duration(hours: 12);

  /// Minimum completed navigations required before prompting.
  static const int requiredNavCount = 2;

  /// Cooldown enforced after showing or tapping "Not now".
  static const Duration cooldownDuration = Duration(days: 90);

  /// Trailing window enforced for [maxPromptsPerYear].
  static const Duration annualWindowDuration = Duration(days: 365);

  /// Maximum number of prompts shown within [annualWindowDuration].
  static const int maxPromptsPerYear = 2;

  /// `SharedPreferences` key storing cumulative navigation count.
  static const String navCountPrefsKey = 'review_prompt_nav_count';

  /// `SharedPreferences` key storing the last shown/dismissed UTC timestamp (ms).
  static const String lastShownAtPrefsKey = 'review_prompt_last_shown_at';

  /// `SharedPreferences` key storing recent prompt show UTC timestamps (ms strings).
  static const String shownTimestampsPrefsKey =
      'review_prompt_shown_timestamps';

  /// `SharedPreferences` key storing permanent user opt-out ("Don't ask again").
  static const String optedOutPrefsKey = 'review_prompt_opted_out';

  final Future<SharedPreferences> Function() _prefsProvider;
  final ReviewPromptRemoteConfigSource _remoteConfigSource;
  final DateTime Function() _clock;

  Future<void>? _remoteConfigInitFuture;
  Future<void>? _prefsQueue;
  bool _isPromptShowing = false;

  /// Creates a [ReviewPromptService].
  ReviewPromptService({
    Future<SharedPreferences> Function()? prefsProvider,
    ReviewPromptRemoteConfigSource? remoteConfigSource,
    DateTime Function()? clock,
  }) : _prefsProvider = prefsProvider ?? SharedPreferences.getInstance,
       _remoteConfigSource =
           remoteConfigSource ?? FirebaseReviewPromptRemoteConfigSource(),
       _clock = clock ?? DateTime.now;

  /// Whether a prompt presentation flow is currently active in memory.
  bool get isPromptShowing => _isPromptShowing;

  /// Active Remote Config variant string (`'after_2_navs'` by default).
  String get activeVariant => _remoteConfigSource.getVariant();

  /// Initializes Remote Config defaults and triggers a bounded non-blocking fetch.
  Future<void> initRemoteConfig() {
    return _remoteConfigInitFuture ??= _remoteConfigSource
        .initAndFetch()
        .catchError((Object _) {});
  }

  /// Acquires the in-memory presentation lock if no presentation is active.
  bool tryBeginPromptPresentation() {
    if (_isPromptShowing) {
      return false;
    }
    _isPromptShowing = true;
    return true;
  }

  /// Releases the in-memory presentation lock.
  void endPromptPresentation() {
    _isPromptShowing = false;
  }

  /// Reads the persisted navigation count.
  Future<int> getNavCount() {
    return _enqueuePrefsOperation<int>(() async {
      final prefs = await _prefsProvider();
      return prefs.getInt(navCountPrefsKey) ?? 0;
    });
  }

  /// Increments and persists the cumulative navigation count.
  Future<int> recordNavigation() {
    return _enqueuePrefsOperation<int>(() async {
      final prefs = await _prefsProvider();
      final next = (prefs.getInt(navCountPrefsKey) ?? 0) + 1;
      await prefs.setInt(navCountPrefsKey, next);
      return next;
    });
  }

  /// Returns whether the prompt is currently eligible to display.
  Future<bool> shouldShowPrompt() async {
    final eligibility = await evaluateEligibility();
    return eligibility.shouldShow;
  }

  /// Evaluates all Remote Config, milestone, cooldown, cap, and opt-out rules.
  Future<ReviewPromptEligibility> evaluateEligibility({
    bool ignoreActiveLock = false,
  }) {
    return _enqueuePrefsOperation<ReviewPromptEligibility>(() async {
      final variant = activeVariant;
      final prefs = await _prefsProvider();
      final navCount = prefs.getInt(navCountPrefsKey) ?? 0;

      if (!ignoreActiveLock && _isPromptShowing) {
        return ReviewPromptEligibility(
          shouldShow: false,
          variant: variant,
          navCount: navCount,
        );
      }

      if (variant != after2NavsVariant) {
        return ReviewPromptEligibility(
          shouldShow: false,
          variant: variant,
          navCount: navCount,
        );
      }

      if (prefs.getBool(optedOutPrefsKey) ?? false) {
        return ReviewPromptEligibility(
          shouldShow: false,
          variant: variant,
          navCount: navCount,
        );
      }

      if (navCount < requiredNavCount) {
        return ReviewPromptEligibility(
          shouldShow: false,
          variant: variant,
          navCount: navCount,
        );
      }

      final now = _clock().toUtc();
      final lastShownMs = prefs.getInt(lastShownAtPrefsKey);
      if (lastShownMs != null) {
        final lastShown = DateTime.fromMillisecondsSinceEpoch(
          lastShownMs,
          isUtc: true,
        );
        if (now.difference(lastShown) < cooldownDuration) {
          return ReviewPromptEligibility(
            shouldShow: false,
            variant: variant,
            navCount: navCount,
          );
        }
      }

      final recentShows = _readShownTimestamps(prefs).where(
        (ts) => now.difference(ts) < annualWindowDuration,
      );
      if (recentShows.length >= maxPromptsPerYear) {
        return ReviewPromptEligibility(
          shouldShow: false,
          variant: variant,
          navCount: navCount,
        );
      }

      return ReviewPromptEligibility(
        shouldShow: true,
        variant: variant,
        navCount: navCount,
      );
    });
  }

  /// Records prompt presentation timestamp and increments the trailing annual count.
  Future<void> markShown() {
    return _enqueuePrefsOperation<void>(() async {
      final prefs = await _prefsProvider();
      final now = _clock().toUtc();
      final nowMs = now.millisecondsSinceEpoch;
      await prefs.setInt(lastShownAtPrefsKey, nowMs);

      final updatedTimestamps = _readShownTimestamps(prefs)
          .where((ts) => now.difference(ts) < annualWindowDuration)
          .map((ts) => ts.millisecondsSinceEpoch.toString())
          .toList(growable: true)
        ..add(nowMs.toString());
      await prefs.setStringList(shownTimestampsPrefsKey, updatedTimestamps);
    });
  }

  /// Persists a 90-day cooldown when the user taps "Not now".
  Future<void> recordNotNow() {
    return _enqueuePrefsOperation<void>(() async {
      final prefs = await _prefsProvider();
      final nowMs = _clock().toUtc().millisecondsSinceEpoch;
      await prefs.setInt(lastShownAtPrefsKey, nowMs);
    });
  }

  /// Ensures a 90-day cooldown timestamp is stored if not already persisted.
  Future<void> recordCooldownIfUnset() {
    return _enqueuePrefsOperation<void>(() async {
      final prefs = await _prefsProvider();
      final existing = prefs.getInt(lastShownAtPrefsKey);
      if (existing != null) {
        final now = _clock().toUtc();
        final lastShown = DateTime.fromMillisecondsSinceEpoch(
          existing,
          isUtc: true,
        );
        if (now.difference(lastShown) < cooldownDuration) {
          return;
        }
      }
      await prefs.setInt(
        lastShownAtPrefsKey,
        _clock().toUtc().millisecondsSinceEpoch,
      );
    });
  }

  /// Permanently opts the user out when they tap "Don't ask again".
  Future<void> markOptedOut() {
    return _enqueuePrefsOperation<void>(() async {
      final prefs = await _prefsProvider();
      await prefs.setBool(optedOutPrefsKey, true);
    });
  }

  List<DateTime> _readShownTimestamps(SharedPreferences prefs) {
    final raw = prefs.getStringList(shownTimestampsPrefsKey);
    if (raw == null) {
      return <DateTime>[];
    }
    final parsed = <DateTime>[];
    for (final entry in raw) {
      final ms = int.tryParse(entry);
      if (ms != null) {
        parsed.add(DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true));
      }
    }
    return parsed;
  }

  Future<T> _enqueuePrefsOperation<T>(Future<T> Function() action) {
    final previous = _prefsQueue;
    final completer = Completer<T>();

    Future<void> run() async {
      try {
        completer.complete(await action());
      } catch (error, stackTrace) {
        completer.completeError(error, stackTrace);
      }
    }

    late final Future<void> current;
    current = (previous == null ? run() : previous.whenComplete(run)).whenComplete(
      () {
        if (identical(_prefsQueue, current)) {
          _prefsQueue = null;
        }
      },
    );
    _prefsQueue = current;
    return completer.future;
  }
}
