import 'dart:async';

import 'package:bikespotnyc/core/analytics/analytics_service.dart';
import 'package:bikespotnyc/core/models/secure_spot.dart';
import 'package:bikespotnyc/features/spot_details/street_view_launcher.dart';
// ignore: deprecated_member_use
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

/// Launches external provider reservation/info links for a [SecureSpot] and
/// logs `secure_hub_booking_opened` once per tap.
class SecureBookingLauncher {
  SecureBookingLauncher._();

  /// Validates and parses [rawUrl] into an `http`/`https` [Uri] with a host.
  static Uri? parseValidBookingUri(String? rawUrl) {
    if (rawUrl == null) return null;
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty) return null;
    final uri = Uri.tryParse(trimmed);
    if (uri == null) return null;
    final scheme = uri.scheme.toLowerCase();
    if ((scheme != 'https' && scheme != 'http') || uri.host.isEmpty) {
      return null;
    }
    return uri;
  }

  /// Opens [spot.bookingUrl] externally and returns `true` if launched.
  static Future<bool> launchBookingUrl(
    BuildContext context, {
    required SecureSpot spot,
    required AnalyticsService analytics,
    ValueChanged<String>? onErrorMessage,
    bool? isIOSOverride,
    ExternalUrlCanLaunch? canLaunchUrlFn,
    ExternalUrlLaunch? launchUrlFn,
  }) async {
    final uri = parseValidBookingUri(spot.bookingUrl);
    final isIOS =
        isIOSOverride ?? (defaultTargetPlatform == TargetPlatform.iOS);
    if (uri == null) {
      _notifyError(
        context,
        isIOS: isIOS,
        message: 'Provider link is unavailable for this location.',
        onErrorMessage: onErrorMessage,
      );
      return false;
    }

    unawaited(analytics.logSecureHubBookingOpened(spot));

    final canLaunch = canLaunchUrlFn ?? canLaunchUrl;
    final launch =
        launchUrlFn ??
        ((Uri target, LaunchMode mode) => launchUrl(target, mode: mode));

    try {
      final supported = await canLaunch(uri);
      if (supported) {
        final ok = await launch(uri, LaunchMode.externalApplication);
        if (ok) {
          return true;
        }
      }
    } catch (error) {
      debugPrint('Secure booking launch failed ($uri): $error');
    }

    if (context.mounted) {
      _notifyError(
        context,
        isIOS: isIOS,
        message: 'Could not open provider link right now.',
        onErrorMessage: onErrorMessage,
      );
    }
    return false;
  }

  static void _notifyError(
    BuildContext context, {
    required bool isIOS,
    required String message,
    ValueChanged<String>? onErrorMessage,
  }) {
    if (onErrorMessage != null) {
      onErrorMessage(message);
      return;
    }
    if (!context.mounted) return;
    if (isIOS) {
      unawaited(
        showCupertinoDialog<void>(
          context: context,
          builder: (dialogContext) => CupertinoAlertDialog(
            title: const Text('Link Unavailable'),
            content: Text(message),
            actions: <CupertinoDialogAction>[
              CupertinoDialogAction(
                isDefaultAction: true,
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text('OK'),
              ),
            ],
          ),
        ),
      );
    } else {
      ScaffoldMessenger.maybeOf(
        context,
      )?.showSnackBar(SnackBar(content: Text(message)));
    }
  }
}
