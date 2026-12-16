import 'package:bikespotnyc/core/models/parking_spot.dart';
// ignore: deprecated_member_use
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// Platform-adaptive scrollable body for displaying a [ParkingSpot].
class AdaptiveDetailsBody extends StatelessWidget {
  /// Parking spot details rendered in the view.
  final ParkingSpot parkingSpot;

  /// Callback invoked when the user taps the Navigate button.
  final VoidCallback onNavigatePressed;

  /// Creates an [AdaptiveDetailsBody].
  const AdaptiveDetailsBody({
    super.key,
    required this.parkingSpot,
    required this.onNavigatePressed,
  });

  @override
  Widget build(BuildContext context) {
    final isIOS = defaultTargetPlatform == TargetPlatform.iOS;
    final cupertinoTheme = isIOS ? CupertinoTheme.of(context) : null;
    final materialTheme = isIOS ? null : Theme.of(context);

    final titleStyle = isIOS
        ? cupertinoTheme!.textTheme.navLargeTitleTextStyle
        : materialTheme!.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.bold,
          );

    final bodyStyle = isIOS
        ? cupertinoTheme!.textTheme.textStyle
        : materialTheme!.textTheme.bodyLarge;

    final fallbackBackground = isIOS
        ? CupertinoColors.secondarySystemBackground.resolveFrom(context)
        : materialTheme!.colorScheme.surfaceContainerHighest;
    final fallbackIconColor = isIOS
        ? CupertinoColors.secondaryLabel.resolveFrom(context)
        : materialTheme!.colorScheme.onSurfaceVariant;

    final imageWidget = Image.asset(
      parkingSpot.rackType.imagePath,
      height: 200,
      width: double.infinity,
      fit: BoxFit.cover,
      semanticLabel: '${parkingSpot.rackType.displayName} bicycle rack photo',
      errorBuilder: (context, error, stackTrace) {
        debugPrint(
          'Failed to load rack image (${parkingSpot.rackType.imagePath}): $error',
        );
        return Semantics(
          container: true,
          image: true,
          label: 'Rack photo unavailable',
          child: Container(
            height: 200,
            width: double.infinity,
            color: fallbackBackground,
            child: Icon(
              Icons.image_not_supported,
              size: 100,
              color: fallbackIconColor,
            ),
          ),
        );
      },
    );

    final navigateButton = Semantics(
      hint: 'Opens map selection for directions',
      child: isIOS
          ? CupertinoButton.filled(
              minimumSize: const Size(120, 44),
              onPressed: onNavigatePressed,
              child: const Text('Navigate'),
            )
          : ElevatedButton(
              style: ElevatedButton.styleFrom(
                minimumSize: const Size(120, 48),
              ),
              onPressed: onNavigatePressed,
              child: const Text('Navigate'),
            ),
    );

    return SafeArea(
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                label: 'Site ID ${parkingSpot.siteId}',
                child: Text(parkingSpot.siteId, style: titleStyle),
              ),
              const SizedBox(height: 16),
              imageWidget,
              const SizedBox(height: 16),
              Text('Borough: ${parkingSpot.borough}', style: bodyStyle),
              const SizedBox(height: 8),
              Text(
                'Rack Type: ${parkingSpot.rackType.displayName}',
                style: bodyStyle,
              ),
              const SizedBox(height: 32),
              Center(child: navigateButton),
            ],
          ),
        ),
      ),
    );
  }
}
