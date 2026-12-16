import 'package:bikespotnyc/core/models/parking_spot.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:flutter/foundation.dart';

/// Destination sink for structured analytics events.
abstract interface class AnalyticsSink {
  /// Records an event [name] with normalized [parameters].
  Future<void> logEvent(String name, Map<String, Object> parameters);
}

/// [AnalyticsSink] backed by [FirebaseAnalytics].
class FirebaseAnalyticsSink implements AnalyticsSink {
  /// Creates a [FirebaseAnalyticsSink].
  ///
  /// When [analytics] is omitted, [FirebaseAnalytics.instance] is resolved lazily
  /// when events are logged.
  FirebaseAnalyticsSink({FirebaseAnalytics? analytics}) : _analytics = analytics;

  final FirebaseAnalytics? _analytics;

  @override
  Future<void> logEvent(String name, Map<String, Object> parameters) {
    final analytics = _analytics ?? FirebaseAnalytics.instance;
    return analytics.logEvent(name: name, parameters: parameters);
  }
}

/// Centralized analytics dispatcher supporting multiple isolated [AnalyticsSink]s.
class AnalyticsService {
  /// Creates an [AnalyticsService].
  ///
  /// Defaults to a single [FirebaseAnalyticsSink] when [sinks] is omitted.
  AnalyticsService({
    List<AnalyticsSink>? sinks,
    void Function(Object error, StackTrace stackTrace)? onError,
  }) : _sinks = List<AnalyticsSink>.unmodifiable(
         sinks ?? <AnalyticsSink>[FirebaseAnalyticsSink()],
       ),
       _onError = onError;

  final List<AnalyticsSink> _sinks;
  final void Function(Object error, StackTrace stackTrace)? _onError;

  /// Logs a view event when a user taps a [spot] to open its details screen.
  Future<void> logParkingDetailsViewed(ParkingSpot spot) {
    return _dispatch('parking_details', <String, Object>{
      'borough': spot.borough,
      'site_id': spot.siteId,
      'rack_type': spot.rackType.displayName,
    });
  }

  /// Logs a navigation event when a user starts directions to a [spot].
  Future<void> logNavigationStarted(ParkingSpot spot) {
    return _dispatch('navigation', <String, Object>{
      'borough': spot.borough,
      'site_id': spot.siteId,
      'rack_type': spot.rackType.displayName,
    });
  }

  /// Logs once when the Wave 2 indie review & share prompt is displayed.
  Future<void> logReviewPromptShown({
    required String variant,
    required int navCount,
  }) {
    return _dispatch('review_prompt_shown', <String, Object>{
      'variant': variant,
      'nav_count': navCount,
    });
  }

  /// Logs once when a user taps an action on the review & share prompt.
  Future<void> logReviewPromptAction({
    required String action,
    required String variant,
    required int navCount,
  }) {
    return _dispatch('review_prompt_action', <String, Object>{
      'action': action,
      'variant': variant,
      'nav_count': navCount,
    });
  }

  /// Logs once when a user selects a parking spot map filter chip.
  Future<void> logMapFilterChanged({required String filter}) {
    return _dispatch('map_filter_changed', <String, Object>{
      'filter': filter,
    });
  }

  Future<void> _dispatch(String name, Map<String, Object> parameters) async {
    final safeParameters = Map<String, Object>.unmodifiable(parameters);
    for (final sink in _sinks) {
      try {
        await sink.logEvent(name, safeParameters);
      } catch (error, stackTrace) {
        if (_onError != null) {
          _onError(error, stackTrace);
        } else {
          debugPrint('Analytics sink failed for $name: $error');
        }
      }
    }
  }
}
