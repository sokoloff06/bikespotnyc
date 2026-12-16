import 'dart:async';

import 'package:bikespotnyc/core/analytics/analytics_service.dart';
import 'package:bikespotnyc/core/models/parking_spot.dart';
import 'package:bikespotnyc/features/spot_details/widgets/adaptive_details_body.dart';
// ignore: deprecated_member_use
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:map_launcher/map_launcher.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

/// Detail screen displaying a selected [ParkingSpot] and turn-by-turn actions.
class ParkingSpotDetails extends StatelessWidget {
  /// Parking spot displayed by this screen.
  final ParkingSpot parkingSpot;

  /// Optional analytics override for dependency injection and testing.
  final AnalyticsService? analyticsService;

  /// Creates a [ParkingSpotDetails] screen.
  const ParkingSpotDetails({
    super.key,
    required this.parkingSpot,
    this.analyticsService,
  });

  Future<void> _showMapSelection(BuildContext context) async {
    final analytics = analyticsService ?? context.read<AnalyticsService>();
    unawaited(analytics.logNavigationStarted(parkingSpot));

    final lat = parkingSpot.latitude;
    final lng = parkingSpot.longitude;
    final title = 'Parking Spot: ${parkingSpot.siteId}';

    if (!context.mounted) return;

    const myMaps = <MapApp>[MapApp.apple, MapApp.google, MapApp.waze];

    if (defaultTargetPlatform == TargetPlatform.iOS) {
      final directionsRequest = MapLauncher.directions(
        LocationCoords(lat, lng),
      );
      final availableMaps = await directionsRequest.getSupportedMaps(myMaps);
      if (!context.mounted) return;

      // Use CupertinoActionSheet for iOS.
      showCupertinoModalPopup<void>(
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
    } else {
      // Use the Google Maps navigation intent for turn-by-turn directions.
      final uri = Uri.parse('geo:$lat,$lng?q=$lat,$lng($title)');
      try {
        if (await canLaunchUrl(uri)) {
          await launchUrl(uri);
        } else {
          // Fallback if the specific intent fails (e.g., Google Maps not installed).
          final markerRequest = MapLauncher.marker(LocationCoords(lat, lng));
          final availableMaps = await markerRequest.getSupportedMaps(myMaps);
          if (availableMaps.isNotEmpty) {
            await availableMaps.first.show();
          } else {
            throw 'No map apps installed';
          }
        }
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Could not launch maps. No map apps installed?'),
            ),
          );
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final body = AdaptiveDetailsBody(
      parkingSpot: parkingSpot,
      onNavigatePressed: () => _showMapSelection(context),
    );

    if (defaultTargetPlatform == TargetPlatform.iOS) {
      final canPop = Navigator.maybeOf(context)?.canPop() ?? false;
      return CupertinoPageScaffold(
        navigationBar: CupertinoNavigationBar(
          middle: const Text('Parking Spot Details'),
          leading: canPop
              ? MergeSemantics(
                  child: Semantics(
                    button: true,
                    label: CupertinoLocalizations.of(context).backButtonLabel,
                    child: const CupertinoNavigationBarBackButton(),
                  ),
                )
              : null,
        ),
        backgroundColor: CupertinoTheme.of(context).scaffoldBackgroundColor,
        child: body,
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Parking Spot Details')),
      body: body,
    );
  }
}
