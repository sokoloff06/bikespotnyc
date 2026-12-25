import 'dart:async';

import 'package:bikespotnyc/core/analytics/analytics_service.dart';
import 'package:bikespotnyc/core/models/parking_spot.dart';
import 'package:bikespotnyc/features/crowd_reports/models/spot_report_models.dart';
import 'package:bikespotnyc/features/spot_details/street_metadata_formatter.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

/// Official NYC 311 / DOT handoff utility (no public NYC 311 write API exists).
class NycDotReportLauncher {
  /// Verified NYC 311 Bike Rack Complaint portal article (damaged, missing,
  /// loose, graffiti, abandoned usable bike).
  static final Uri nyc311BikeRackComplaintUri = Uri.parse(
    'https://portal.311.nyc.gov/article/?kanumber=KA-01072',
  );

  /// Verified NYC 311 Bike Rack Request portal article (new public rack).
  static final Uri nyc311BikeRackRequestUri = Uri.parse(
    'https://portal.311.nyc.gov/article/?kanumber=KA-02576',
  );

  /// Official NYC 311 text messaging shortcode.
  static const String nyc311SmsNumber = '311692';

  /// Official NYC 311 phone number.
  static const String nyc311PhoneNumber = '311';

  /// Formats a concise, paste-ready report for NYC DOT / 311.
  static String formatDotReportText(
    ParkingSpot spot, {
    SpotReportStatus? issueStatus,
  }) {
    final issueLine = (issueStatus ?? SpotReportStatus.damaged)
        .dotIssueDescription;
    final title = StreetMetadataFormatter.primaryTitle(spot);
    final crossStreets = StreetMetadataFormatter.crossStreetSubtitle(spot);
    final neighborhood = StreetMetadataFormatter.neighborhoodLine(spot);
    final coords =
        '${spot.latitude.toStringAsFixed(5)}, ${spot.longitude.toStringAsFixed(5)}';

    final buffer = StringBuffer()
      ..writeln('NYC DOT Bike Rack Issue: $issueLine')
      ..writeln('Site ID: ${spot.siteId}')
      ..writeln('Location: $title');
    if (crossStreets != null && crossStreets.isNotEmpty) {
      buffer.writeln('Cross streets: $crossStreets');
    }
    if (neighborhood.isNotEmpty) {
      buffer.writeln('Area: $neighborhood');
    }
    buffer
      ..writeln('Rack type: ${spot.rackType.displayName}')
      ..write('Coordinates: $coords');
    return buffer.toString();
  }

  /// Builds an `sms:311692?body=...` URI strictly using `%20` percent encoding.
  static Uri buildSmsUri(String body) {
    final encoded = Uri.encodeComponent(body);
    return Uri.parse('sms:$nyc311SmsNumber?body=$encoded');
  }

  /// Builds a `tel:311` URI.
  static Uri buildCallUri() => Uri.parse('tel:$nyc311PhoneNumber');

  /// Copies the formatted report text to the clipboard.
  static Future<bool> copyReportOnly({
    required ParkingSpot spot,
    required AnalyticsService analytics,
    SpotReportStatus? issueStatus,
    Future<void> Function(String text)? clipboardWriter,
  }) async {
    final text = formatDotReportText(spot, issueStatus: issueStatus);
    final ok = await _copyToClipboard(text, clipboardWriter: clipboardWriter);
    unawaited(
      analytics.logDot311HandoffOpened(
        spot,
        channel: 'copy_only',
        issueStatus: issueStatus?.wireValue,
      ),
    );
    return ok;
  }

  /// Copies the formatted report text and opens NYC 311 `KA-01072` in browser.
  static Future<bool> copyAndOpen311Web({
    required ParkingSpot spot,
    required AnalyticsService analytics,
    SpotReportStatus? issueStatus,
    Future<void> Function(String text)? clipboardWriter,
    Future<bool> Function(Uri uri)? canLaunchUrlFn,
    Future<bool> Function(Uri uri, LaunchMode mode)? launchUrlFn,
    void Function(String message)? onErrorMessage,
  }) async {
    final text = formatDotReportText(spot, issueStatus: issueStatus);
    await _copyToClipboard(text, clipboardWriter: clipboardWriter);
    final launched = await _launch(
      nyc311BikeRackComplaintUri,
      canLaunchUrlFn: canLaunchUrlFn,
      launchUrlFn: launchUrlFn,
    );
    if (launched) {
      unawaited(
        analytics.logDot311HandoffOpened(
          spot,
          channel: 'web_311',
          issueStatus: issueStatus?.wireValue,
        ),
      );
    } else {
      onErrorMessage?.call(
        'Details copied. Could not open NYC 311 in browser — visit portal.311.nyc.gov.',
      );
    }
    return launched;
  }

  /// Opens the user's SMS app pre-addressed to `311-692` with report details.
  static Future<bool> open311Sms({
    required ParkingSpot spot,
    required AnalyticsService analytics,
    SpotReportStatus? issueStatus,
    Future<bool> Function(Uri uri)? canLaunchUrlFn,
    Future<bool> Function(Uri uri, LaunchMode mode)? launchUrlFn,
    void Function(String message)? onErrorMessage,
  }) async {
    final text = formatDotReportText(spot, issueStatus: issueStatus);
    final uri = buildSmsUri(text);
    final launched = await _launch(
      uri,
      canLaunchUrlFn: canLaunchUrlFn,
      launchUrlFn: launchUrlFn,
    );
    if (launched) {
      unawaited(
        analytics.logDot311HandoffOpened(
          spot,
          channel: 'sms_311',
          issueStatus: issueStatus?.wireValue,
        ),
      );
    } else {
      onErrorMessage?.call(
        'SMS app unavailable. Copy details and text 311-692 or open NYC 311 online.',
      );
    }
    return launched;
  }

  /// Opens the phone dialer for `311`.
  static Future<bool> call311({
    required ParkingSpot spot,
    required AnalyticsService analytics,
    SpotReportStatus? issueStatus,
    Future<bool> Function(Uri uri)? canLaunchUrlFn,
    Future<bool> Function(Uri uri, LaunchMode mode)? launchUrlFn,
    void Function(String message)? onErrorMessage,
  }) async {
    final launched = await _launch(
      buildCallUri(),
      canLaunchUrlFn: canLaunchUrlFn,
      launchUrlFn: launchUrlFn,
    );
    if (launched) {
      unawaited(
        analytics.logDot311HandoffOpened(
          spot,
          channel: 'call_311',
          issueStatus: issueStatus?.wireValue,
        ),
      );
    } else {
      onErrorMessage?.call('Phone dialer unavailable. Dial 311 directly.');
    }
    return launched;
  }

  static Future<bool> _copyToClipboard(
    String text, {
    Future<void> Function(String text)? clipboardWriter,
  }) async {
    try {
      if (clipboardWriter != null) {
        await clipboardWriter(text);
      } else {
        await Clipboard.setData(ClipboardData(text: text));
      }
      return true;
    } catch (error) {
      debugPrint('Failed to copy NYC DOT report text: $error');
      return false;
    }
  }

  static Future<bool> _launch(
    Uri uri, {
    Future<bool> Function(Uri uri)? canLaunchUrlFn,
    Future<bool> Function(Uri uri, LaunchMode mode)? launchUrlFn,
  }) async {
    final canLaunch = canLaunchUrlFn ?? canLaunchUrl;
    final launch =
        launchUrlFn ?? ((Uri target, LaunchMode mode) => launchUrl(target, mode: mode));
    try {
      if (uri.scheme == 'http' || uri.scheme == 'https') {
        if (await launch(uri, LaunchMode.externalApplication)) {
          return true;
        }
        return await launch(uri, LaunchMode.platformDefault);
      }
      if (await canLaunch(uri)) {
        return await launch(uri, LaunchMode.externalApplication);
      }
      return false;
    } catch (error) {
      debugPrint('Failed to launch NYC 311 URI $uri: $error');
      return false;
    }
  }
}
