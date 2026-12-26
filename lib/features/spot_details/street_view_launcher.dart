import 'dart:async';

import 'package:bikespotnyc/core/analytics/analytics_service.dart';
import 'package:bikespotnyc/core/models/parking_spot.dart';
// ignore: deprecated_member_use
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

/// Abstraction over external URL launching for unit testing.
typedef ExternalUrlCanLaunch = Future<bool> Function(Uri uri);
typedef ExternalUrlLaunch = Future<bool> Function(Uri uri, LaunchMode mode);

/// Launches external Street View / panoramic imagery for a [ParkingSpot] and
/// logs `street_view_opened` once per tap.
class StreetViewLauncher {
  StreetViewLauncher._();

  /// Resolves the ordered list of Street View URIs to attempt for [spot].
  static List<Uri> candidateUris(
    ParkingSpot spot, {
    required bool isIOS,
  }) {
    final lat = spot.latitude;
    final lng = spot.longitude;
    final webFallback = Uri.parse(
      'https://www.google.com/maps/@?api=1&map_action=pano&viewpoint=$lat,$lng',
    );
    if (isIOS) {
      return <Uri>[
        Uri.parse('comgooglemaps://?center=$lat,$lng&mapmode=streetview'),
        webFallback,
      ];
    }
    return <Uri>[
      Uri.parse('google.streetview:cbll=$lat,$lng'),
      webFallback,
    ];
  }

  /// Launches Street View for [spot] and returns `true` when an external app
  /// accepted the request.
  static Future<bool> launchStreetView(
    BuildContext context, {
    required ParkingSpot spot,
    required AnalyticsService analytics,
    ValueChanged<String>? onErrorMessage,
    bool? isIOSOverride,
    ExternalUrlCanLaunch? canLaunchUrlFn,
    ExternalUrlLaunch? launchUrlFn,
  }) async {
    final isIOS =
        isIOSOverride ?? (defaultTargetPlatform == TargetPlatform.iOS);
    final platformName = isIOS ? 'ios' : 'android';
    unawaited(analytics.logStreetViewOpened(spot, platform: platformName));

    final canLaunch = canLaunchUrlFn ?? canLaunchUrl;
    final launch =
        launchUrlFn ??
        ((Uri uri, LaunchMode mode) => launchUrl(uri, mode: mode));

    final uris = candidateUris(spot, isIOS: isIOS);
    var launched = false;
    for (final uri in uris) {
      try {
        final supported = await canLaunch(uri);
        if (!supported) {
          continue;
        }
        final ok = await launch(uri, LaunchMode.externalApplication);
        if (ok) {
          launched = true;
          break;
        }
      } catch (error) {
        debugPrint('Street View launch attempt failed ($uri): $error');
      }
    }

    if (launched) {
      return true;
    }

    const errorMessage = 'Could not open Street View right now.';
    if (onErrorMessage != null) {
      onErrorMessage(errorMessage);
    } else if (context.mounted) {
      if (isIOS) {
        await showCupertinoDialog<void>(
          context: context,
          builder: (dialogContext) => CupertinoAlertDialog(
            title: const Text('Street View Unavailable'),
            content: const Text(errorMessage),
            actions: <CupertinoDialogAction>[
              CupertinoDialogAction(
                isDefaultAction: true,
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text('OK'),
              ),
            ],
          ),
        );
      } else {
        ScaffoldMessenger.maybeOf(
          context,
        )?.showSnackBar(const SnackBar(content: Text(errorMessage)));
      }
    }
    return false;
  }
}
