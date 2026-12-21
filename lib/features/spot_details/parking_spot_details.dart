import 'package:bikespotnyc/core/analytics/analytics_service.dart';
import 'package:bikespotnyc/core/models/parking_spot.dart';
import 'package:bikespotnyc/features/spot_details/spot_directions_launcher.dart';
import 'package:bikespotnyc/features/spot_details/street_view_launcher.dart';
import 'package:bikespotnyc/features/spot_details/widgets/adaptive_details_body.dart';
// ignore: deprecated_member_use
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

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

  Future<void> _showMapSelection(BuildContext context) {
    final analytics = analyticsService ?? context.read<AnalyticsService>();
    return SpotDirectionsLauncher.launchDirections(
      context,
      spot: parkingSpot,
      analytics: analytics,
    );
  }

  Future<void> _openStreetView(BuildContext context) {
    final analytics = analyticsService ?? context.read<AnalyticsService>();
    return StreetViewLauncher.launchStreetView(
      context,
      spot: parkingSpot,
      analytics: analytics,
    );
  }

  @override
  Widget build(BuildContext context) {
    final body = AdaptiveDetailsBody(
      parkingSpot: parkingSpot,
      onNavigatePressed: () => _showMapSelection(context),
      onStreetViewPressed: () => _openStreetView(context),
    );

    if (defaultTargetPlatform == TargetPlatform.iOS) {
      final canPop = Navigator.maybeOf(context)?.canPop() ?? false;
      return CupertinoPageScaffold(
        navigationBar: CupertinoNavigationBar(
          middle: const Text('Parking Spot Details'),
          leading: canPop
              ? Semantics(
                  button: true,
                  excludeSemantics: true,
                  label: CupertinoLocalizations.of(context).backButtonLabel,
                  child: const CupertinoNavigationBarBackButton(),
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
