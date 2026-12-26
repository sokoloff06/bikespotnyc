import 'package:bikespotnyc/core/models/parking_spot.dart';
import 'package:bikespotnyc/features/spot_details/street_metadata_formatter.dart';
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

  /// Optional callback invoked when the user taps the Street View button.
  final VoidCallback? onStreetViewPressed;

  /// Whether [parkingSpot] is currently saved/bookmarked.
  final bool isSaved;

  /// Optional callback invoked when the user toggles the bookmark state.
  final VoidCallback? onToggleSaved;

  /// Creates an [AdaptiveDetailsBody].
  const AdaptiveDetailsBody({
    super.key,
    required this.parkingSpot,
    required this.onNavigatePressed,
    this.onStreetViewPressed,
    this.isSaved = false,
    this.onToggleSaved,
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

    final secondaryStyle = bodyStyle?.copyWith(
      color: isIOS
          ? CupertinoColors.secondaryLabel.resolveFrom(context)
          : materialTheme!.colorScheme.onSurfaceVariant,
    );

    final fallbackBackground = isIOS
        ? CupertinoColors.secondarySystemBackground.resolveFrom(context)
        : materialTheme!.colorScheme.surfaceContainerHighest;
    final fallbackIconColor = isIOS
        ? CupertinoColors.secondaryLabel.resolveFrom(context)
        : materialTheme!.colorScheme.onSurfaceVariant;

    final title = StreetMetadataFormatter.primaryTitle(parkingSpot);
    final crossStreets = StreetMetadataFormatter.crossStreetSubtitle(
      parkingSpot,
    );
    final neighborhood = StreetMetadataFormatter.neighborhoodLine(parkingSpot);
    final installYear = StreetMetadataFormatter.installYear(parkingSpot);
    final showSecondarySiteId = StreetMetadataFormatter.showsSecondarySiteId(
      parkingSpot,
    );

    final imageWidget = ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Image.asset(
        parkingSpot.rackType.imagePath,
        height: 200,
        width: double.infinity,
        fit: BoxFit.cover,
        excludeFromSemantics: true,
        frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
          return Semantics(
            container: true,
            image: true,
            label: '${parkingSpot.rackType.displayName} bicycle rack photo',
            child: child,
          );
        },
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
      ),
    );

    final navigateButton = MergeSemantics(
      child: Semantics(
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
                excludeSemantics: true,
                label: title == parkingSpot.siteId
                    ? 'Site ID ${parkingSpot.siteId}'
                    : title,
                child: Text(title, style: titleStyle),
              ),
              if (crossStreets != null && crossStreets.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(crossStreets, style: secondaryStyle),
              ],
              const SizedBox(height: 16),
              imageWidget,
              const SizedBox(height: 16),
              if (neighborhood.isNotEmpty) ...[
                Text('Area: $neighborhood', style: bodyStyle),
                const SizedBox(height: 8),
              ],
              Text(
                'Rack Type: ${parkingSpot.rackType.displayName}',
                style: bodyStyle,
              ),
              if (installYear != null) ...[
                const SizedBox(height: 8),
                Text('Installed: $installYear', style: secondaryStyle),
              ],
              if (showSecondarySiteId) ...[
                const SizedBox(height: 8),
                Text('Site ID: ${parkingSpot.siteId}', style: secondaryStyle),
              ],
              const SizedBox(height: 32),
              Center(child: navigateButton),
              if (onStreetViewPressed != null) ...[
                const SizedBox(height: 12),
                Center(
                  child: MergeSemantics(
                    child: Semantics(
                      button: true,
                      label: 'Open Street View for $title',
                      child: isIOS
                          ? CupertinoButton(
                              minimumSize: const Size(140, 44),
                              focusColor: CupertinoTheme.of(context).primaryColor,
                              onPressed: onStreetViewPressed,
                              child: const ExcludeSemantics(
                                child: Text('Street View'),
                              ),
                            )
                          : OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size(140, 48),
                              ),
                              onPressed: onStreetViewPressed,
                              icon: const ExcludeSemantics(
                                child: Icon(Icons.streetview_rounded),
                              ),
                              label: const ExcludeSemantics(
                                child: Text('Street View'),
                              ),
                            ),
                    ),
                  ),
                ),
              ],
              if (onToggleSaved != null) ...[
                const SizedBox(height: 12),
                Center(
                  child: MergeSemantics(
                    child: Semantics(
                      button: true,
                      label: isSaved
                          ? 'Remove saved spot'
                          : 'Save parking spot',
                      child: isIOS
                          ? CupertinoButton(
                              minimumSize: const Size(140, 44),
                              focusColor: CupertinoTheme.of(context).primaryColor,
                              onPressed: onToggleSaved,
                              child: ExcludeSemantics(
                                child: Text(isSaved ? 'Saved' : 'Save Spot'),
                              ),
                            )
                          : TextButton.icon(
                              style: TextButton.styleFrom(
                                minimumSize: const Size(140, 48),
                              ),
                              onPressed: onToggleSaved,
                              icon: ExcludeSemantics(
                                child: Icon(
                                  isSaved
                                      ? Icons.bookmark_rounded
                                      : Icons.bookmark_border_rounded,
                                ),
                              ),
                              label: ExcludeSemantics(
                                child: Text(isSaved ? 'Saved' : 'Save Spot'),
                              ),
                            ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
