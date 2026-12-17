import 'dart:async';

import 'package:bikespotnyc/core/analytics/analytics_service.dart';
import 'package:bikespotnyc/core/models/parking_spot.dart';
import 'package:bikespotnyc/features/spot_details/street_metadata_formatter.dart';
// ignore: deprecated_member_use
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:map_launcher/map_launcher.dart';
import 'package:url_launcher/url_launcher.dart';

/// Launches external turn-by-turn directions to a [ParkingSpot] and logs the
/// `navigation` analytics event once per tap.
class SpotDirectionsLauncher {
  SpotDirectionsLauncher._();

  static const List<MapApp> _supportedMaps = <MapApp>[
    MapApp.apple,
    MapApp.google,
    MapApp.waze,
  ];

  /// Opens the platform-appropriate directions chooser/intent for [spot].
  static Future<void> launchDirections(
    BuildContext context, {
    required ParkingSpot spot,
    required AnalyticsService analytics,
    ValueChanged<String>? onErrorMessage,
  }) async {
    unawaited(analytics.logNavigationStarted(spot));

    final lat = spot.latitude;
    final lng = spot.longitude;
    final label = StreetMetadataFormatter.primaryTitle(spot);
    final title = label.isNotEmpty ? label : 'Parking Spot: ${spot.siteId}';

    if (!context.mounted) return;

    if (defaultTargetPlatform == TargetPlatform.iOS) {
      final directionsRequest = MapLauncher.directions(
        LocationCoords(lat, lng),
      );
      final availableMaps = await directionsRequest.getSupportedMaps(
        _supportedMaps,
      );
      if (!context.mounted) return;

      await showCupertinoModalPopup<void>(
        context: context,
        builder: (BuildContext sheetContext) => CupertinoActionSheet(
          title: const Text('Open in Maps'),
          message: const Text('Select a map to get directions'),
          actions: <CupertinoActionSheetAction>[
            for (final map in availableMaps)
              CupertinoActionSheetAction(
                child: Text(map.name),
                onPressed: () {
                  Navigator.pop(sheetContext);
                  map.show();
                },
              ),
          ],
          cancelButton: CupertinoActionSheetAction(
            isDefaultAction: true,
            onPressed: () {
              Navigator.pop(sheetContext);
            },
            child: const Text('Cancel'),
          ),
        ),
      );
      return;
    }

    final encodedTitle = Uri.encodeComponent(title);
    final uri = Uri.parse('geo:$lat,$lng?q=$lat,$lng($encodedTitle)');
    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri);
      } else {
        final markerRequest = MapLauncher.marker(LocationCoords(lat, lng));
        final availableMaps = await markerRequest.getSupportedMaps(
          _supportedMaps,
        );
        if (availableMaps.isNotEmpty) {
          await availableMaps.first.show();
        } else {
          throw 'No map apps installed';
        }
      }
    } catch (_) {
      const errorMessage = 'Could not launch maps. No map apps installed?';
      if (onErrorMessage != null) {
        onErrorMessage(errorMessage);
      } else if (context.mounted) {
        ScaffoldMessenger.maybeOf(
          context,
        )?.showSnackBar(const SnackBar(content: Text(errorMessage)));
      }
    }
  }
}
