import 'package:bikespotnyc/core/models/parking_spot.dart';
import 'package:bikespotnyc/core/models/secure_spot.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:flutter/foundation.dart';

/// Destination sink for structured analytics events.
abstract interface class AnalyticsSink {
  /// Records an event [name] with normalized [parameters].
  Future<void> logEvent(String name, Map<String, Object> parameters);
}

/// Optional capability for [AnalyticsSink]s that persist user properties.
abstract interface class UserPropertySink {
  /// Updates a user property [name] to [value] for cohort comparisons.
  Future<void> setUserProperty(String name, String? value);
}

/// [AnalyticsSink] backed by [FirebaseAnalytics].
class FirebaseAnalyticsSink implements AnalyticsSink, UserPropertySink {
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

  @override
  Future<void> setUserProperty(String name, String? value) {
    final analytics = _analytics ?? FirebaseAnalytics.instance;
    return analytics.setUserProperty(name: name, value: value);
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

  /// Logs once when a user taps Street View on a parking spot card or details screen.
  Future<void> logStreetViewOpened(
    ParkingSpot spot, {
    required String platform,
  }) {
    return _dispatch('street_view_opened', <String, Object>{
      'borough': spot.borough,
      'site_id': spot.siteId,
      'rack_type': spot.rackType.displayName,
      'platform': platform,
    });
  }

  /// Logs once when a user selects a searched, pasted, shared, or recent destination.
  Future<void> logDestinationSearched({
    required String source,
    required String resultType,
  }) {
    return _dispatch('destination_searched', <String, Object>{
      'source': source,
      'result_type': resultType,
    });
  }

  /// Logs once when a user bookmarks or removes a saved parking spot.
  Future<void> logSpotSavedToggled(
    ParkingSpot spot, {
    required bool isSaved,
    required int savedCount,
  }) {
    return _dispatch('spot_saved_toggled', <String, Object>{
      'borough': spot.borough,
      'site_id': spot.siteId,
      'rack_type': spot.rackType.displayName,
      'action': isSaved ? 'saved' : 'removed',
      'saved_count': savedCount,
    });
  }

  /// Logs once when iOS ATT authorization is requested by the timing experiment.
  Future<void> logAttPromptRequested({
    required String variant,
    required String trigger,
  }) {
    return _dispatch('att_prompt_requested', <String, Object>{
      'variant': variant,
      'trigger': trigger,
    });
  }

  /// Logs once when iOS ATT authorization returns a status.
  Future<void> logAttPromptResult({
    required String variant,
    required String trigger,
    required String status,
  }) {
    return _dispatch('att_prompt_result', <String, Object>{
      'variant': variant,
      'trigger': trigger,
      'status': status,
    });
  }

  /// Logs once when the user toggles the Sheltered or Garages overlay or
  /// switches sheltered subcategories.
  ///
  /// Uses `'true'` / `'false'` string encoding for GA4 parameter compatibility.
  Future<void> logSecureLayerToggled({
    required bool enabled,
    required String tierFilter,
  }) {
    return _dispatch('secure_layer_toggled', <String, Object>{
      'enabled': enabled ? 'true' : 'false',
      'tier_filter': tierFilter,
    });
  }

  /// Logs once when the user taps a secure parking provider booking/info link.
  Future<void> logSecureHubBookingOpened(SecureSpot spot) {
    return _dispatch('secure_hub_booking_opened', <String, Object>{
      'secure_id': spot.secureId,
      'operator': spot.operator,
      'security_tier': spot.securityTier.wireValue,
    });
  }

  /// Logs once after a user submits a community bike rack status report.
  ///
  /// Uses `'true'` / `'false'` string encoding for GA4 parameter compatibility.
  Future<void> logSpotReportSubmitted(
    ParkingSpot spot, {
    required String status,
    required bool hasPhoto,
  }) {
    return _dispatch('spot_report_submitted', <String, Object>{
      'borough': spot.borough,
      'site_id': spot.siteId,
      'rack_type': spot.rackType.displayName,
      'status': status,
      'has_photo': hasPhoto ? 'true' : 'false',
    });
  }

  /// Logs once when a user launches or copies an NYC DOT / 311 handoff action.
  Future<void> logDot311HandoffOpened(
    ParkingSpot spot, {
    required String channel,
    String? issueStatus,
  }) {
    return _dispatch('dot_311_handoff_opened', <String, Object>{
      'borough': spot.borough,
      'site_id': spot.siteId,
      'rack_type': spot.rackType.displayName,
      'channel': channel,
      'issue_status': issueStatus ?? 'unspecified',
    });
  }

  /// Logs once when a user flags a community rack photo for moderation.
  Future<void> logSpotPhotoFlagged({
    required String siteId,
    required String reason,
  }) {
    return _dispatch('spot_photo_flagged', <String, Object>{
      'site_id': siteId,
      'reason': reason,
    });
  }

  /// Syncs active Remote Config experiment arms as GA4 user properties so
  /// control vs. treatment cohorts can be compared in GA4 Explorations.
  Future<void> syncExperimentUserProperties({
    required String reviewVariant,
    String? attVariant,
  }) async {
    await _setUserProperty('rc_review_variant', _truncateUserProperty(reviewVariant));
    if (defaultTargetPlatform == TargetPlatform.iOS && attVariant != null) {
      await _setUserProperty('rc_att_variant', _truncateUserProperty(attVariant));
    }
  }

  String _truncateUserProperty(String value) {
    final trimmed = value.trim();
    return trimmed.length <= 36 ? trimmed : trimmed.substring(0, 36);
  }

  Future<void> _setUserProperty(String name, String? value) async {
    for (final sink in _sinks) {
      if (sink is! UserPropertySink) {
        continue;
      }
      try {
        await (sink as UserPropertySink).setUserProperty(name, value);
      } catch (error, stackTrace) {
        if (_onError != null) {
          _onError(error, stackTrace);
        } else {
          debugPrint('Analytics sink failed for user property $name: $error');
        }
      }
    }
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
