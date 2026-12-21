import 'dart:math' as math;

import 'package:bikespotnyc/core/models/parking_spot.dart';
import 'package:bikespotnyc/features/map/widgets/map_overlay_style.dart';
import 'package:bikespotnyc/features/saved_spots/saved_spots_repository.dart';
import 'package:bikespotnyc/features/spot_details/street_metadata_formatter.dart';
// ignore: deprecated_member_use
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

/// Platform-adaptive modal sheet listing bookmarked NYC bicycle parking spots.
class SavedSpotsSheet extends StatelessWidget {
  /// Repository supplying live saved spots updates.
  final SavedSpotsRepository repository;

  /// Optional current user latitude/longitude for distance labels.
  final double? userLatitude;
  final double? userLongitude;

  /// Invoked when the user selects a spot to view it on the map.
  final ValueChanged<ParkingSpot> onSpotSelected;

  /// Invoked when the user taps Navigate on a saved spot row.
  final ValueChanged<ParkingSpot> onNavigatePressed;

  /// Invoked when the user removes a saved spot.
  final ValueChanged<ParkingSpot> onRemovePressed;

  /// Creates a [SavedSpotsSheet].
  const SavedSpotsSheet({
    super.key,
    required this.repository,
    this.userLatitude,
    this.userLongitude,
    required this.onSpotSelected,
    required this.onNavigatePressed,
    required this.onRemovePressed,
  });

  /// Presents [SavedSpotsSheet] using the platform-appropriate modal route.
  static Future<void> show(
    BuildContext context, {
    required SavedSpotsRepository repository,
    double? userLatitude,
    double? userLongitude,
    required ValueChanged<ParkingSpot> onSpotSelected,
    required ValueChanged<ParkingSpot> onNavigatePressed,
    required ValueChanged<ParkingSpot> onRemovePressed,
  }) {
    final sheet = SavedSpotsSheet(
      repository: repository,
      userLatitude: userLatitude,
      userLongitude: userLongitude,
      onSpotSelected: (spot) {
        Navigator.of(context).pop();
        onSpotSelected(spot);
      },
      onNavigatePressed: onNavigatePressed,
      onRemovePressed: onRemovePressed,
    );

    if (defaultTargetPlatform == TargetPlatform.iOS) {
      return showCupertinoModalPopup<void>(
        context: context,
        builder: (_) => sheet,
      );
    }

    return showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => sheet,
    );
  }

  String? _formatDistance(ParkingSpot spot) {
    final lat = userLatitude;
    final lng = userLongitude;
    if (lat == null || lng == null) return null;
    const earthRadiusMiles = 3958.8;
    final dLat = _toRadians(spot.latitude - lat);
    final dLng = _toRadians(spot.longitude - lng);
    final a =
        math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(_toRadians(lat)) *
            math.cos(_toRadians(spot.latitude)) *
            math.sin(dLng / 2) *
            math.sin(dLng / 2);
    final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    final miles = earthRadiusMiles * c;
    if (miles < 0.1) {
      final feet = (miles * 5280).round();
      return '$feet ft';
    }
    return '${miles.toStringAsFixed(1)} mi';
  }

  static double _toRadians(double degrees) => degrees * math.pi / 180.0;

  @override
  Widget build(BuildContext context) {
    final isIOS = defaultTargetPlatform == TargetPlatform.iOS;
    final isDark = MapOverlayStyle.isDark(context);
    final surfaceColor = MapOverlayStyle.surfaceColor(isDark: isDark);
    final foregroundColor = MapOverlayStyle.foregroundColor(isDark: isDark);
    final secondaryColor = MapOverlayStyle.secondaryForegroundColor(
      isDark: isDark,
    );
    final borderColor = MapOverlayStyle.borderColor(isDark: isDark);
    final accentColor = MapOverlayStyle.accentColor(isDark: isDark);
    final baseTextStyle = isIOS
        ? CupertinoTheme.of(context).textTheme.textStyle
        : (Theme.of(context).textTheme.bodyMedium ??
              const TextStyle(fontSize: 14));

    final media = MediaQuery.of(context);
    final availableHeight = math.max(
      140.0,
      media.size.height - media.padding.top,
    );
    final maxHeight = math.min(620.0, availableHeight * 0.78);

    final content = ListenableBuilder(
      listenable: repository,
      builder: (context, _) {
        final entries = repository.entries;
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(
                        'Saved Spots',
                        style: baseTextStyle.copyWith(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: foregroundColor,
                        ),
                      ),
                    ),
                  ),
                  _buildCloseButton(
                    context,
                    isIOS: isIOS,
                    secondaryColor: secondaryColor,
                    accentColor: accentColor,
                  ),
                ],
              ),
            ),
            Divider(height: 1, thickness: 1, color: borderColor),
            Flexible(
              child: entries.isEmpty
                  ? SingleChildScrollView(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            isIOS
                                ? CupertinoIcons.bookmark
                                : Icons.bookmark_border_rounded,
                            size: 36,
                            color: secondaryColor,
                          ),
                          const SizedBox(height: 10),
                          Text(
                            'No saved spots yet',
                            style: baseTextStyle.copyWith(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: foregroundColor,
                            ),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Tap the bookmark icon on any bike rack card to keep favorite spots ready for quick rides.',
                            style: baseTextStyle.copyWith(
                              fontSize: 14,
                              color: secondaryColor,
                              height: 1.35,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    )
                  : ListView.separated(
                      shrinkWrap: true,
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      itemCount: entries.length,
                      separatorBuilder: (_, _) => Divider(
                        height: 1,
                        thickness: 1,
                        indent: 16,
                        endIndent: 16,
                        color: borderColor,
                      ),
                      itemBuilder: (context, index) {
                        final entry = entries[index];
                        final spot = entry.spot;
                        final title = StreetMetadataFormatter.primaryTitle(
                          spot,
                        );
                        final neighborhood =
                            StreetMetadataFormatter.neighborhoodLine(spot);
                        final distance = _formatDistance(spot);
                        final subParts = <String>[
                          spot.rackType.displayName,
                          if (neighborhood.isNotEmpty) neighborhood,
                          ?distance,
                        ];
                        final subtitle = subParts.join(' · ');

                        return Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 4,
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: MergeSemantics(
                                  child: Semantics(
                                    button: true,
                                    hint: 'Centers map on this saved bike rack',
                                    child: isIOS
                                        ? CupertinoButton(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 6,
                                              vertical: 10,
                                            ),
                                            alignment: Alignment.centerLeft,
                                            minimumSize: const Size(44, 44),
                                            focusColor: accentColor,
                                            onPressed: () =>
                                                onSpotSelected(spot),
                                            child: _buildRowText(
                                              title: title,
                                              subtitle: subtitle,
                                              baseTextStyle: baseTextStyle,
                                              foregroundColor: foregroundColor,
                                              secondaryColor: secondaryColor,
                                            ),
                                          )
                                        : InkWell(
                                            borderRadius: BorderRadius.circular(
                                              12,
                                            ),
                                            focusColor: accentColor.withValues(
                                              alpha: 0.25,
                                            ),
                                            onTap: () => onSpotSelected(spot),
                                            child: ConstrainedBox(
                                              constraints: const BoxConstraints(
                                                minHeight: 48,
                                              ),
                                              child: Padding(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 6,
                                                      vertical: 10,
                                                    ),
                                                child: _buildRowText(
                                                  title: title,
                                                  subtitle: subtitle,
                                                  baseTextStyle: baseTextStyle,
                                                  foregroundColor:
                                                      foregroundColor,
                                                  secondaryColor:
                                                      secondaryColor,
                                                ),
                                              ),
                                            ),
                                          ),
                                  ),
                                ),
                              ),
                              _buildActionIcon(
                                isIOS: isIOS,
                                icon: isIOS
                                    ? CupertinoIcons.location_north_fill
                                    : Icons.directions_bike,
                                color: accentColor,
                                label: 'Navigate to $title',
                                onPressed: () => onNavigatePressed(spot),
                              ),
                              _buildActionIcon(
                                isIOS: isIOS,
                                icon: isIOS
                                    ? CupertinoIcons.bookmark_fill
                                    : Icons.bookmark_remove_rounded,
                                color: isDark
                                    ? const Color(0xFFFBBF24)
                                    : const Color(0xFFB45309),
                                label: 'Remove $title from saved spots',
                                onPressed: () => onRemovePressed(spot),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );

    final card = isIOS
        ? DecoratedBox(
            decoration: BoxDecoration(
              color: surfaceColor,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(20),
              ),
              border: Border.all(color: borderColor, width: 1.0),
            ),
            child: ClipRRect(
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(20),
              ),
              child: content,
            ),
          )
        : Material(
            color: surfaceColor,
            shape: RoundedRectangleBorder(
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(20),
              ),
              side: BorderSide(color: borderColor, width: 1.0),
            ),
            clipBehavior: Clip.antiAlias,
            child: content,
          );

    return SafeArea(
      top: false,
      child: Align(
        alignment: Alignment.bottomCenter,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: 540, maxHeight: maxHeight),
          child: Semantics(
            role: SemanticsRole.dialog,
            scopesRoute: true,
            namesRoute: true,
            explicitChildNodes: true,
            label: 'Saved Spots',
            child: card,
          ),
        ),
      ),
    );
  }

  Widget _buildRowText({
    required String title,
    required String subtitle,
    required TextStyle baseTextStyle,
    required Color foregroundColor,
    required Color secondaryColor,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          title,
          style: baseTextStyle.copyWith(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: foregroundColor,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          subtitle,
          style: baseTextStyle.copyWith(fontSize: 13, color: secondaryColor),
        ),
      ],
    );
  }

  Widget _buildActionIcon({
    required bool isIOS,
    required IconData icon,
    required Color color,
    required String label,
    required VoidCallback onPressed,
  }) {
    return MergeSemantics(
      child: Semantics(
        button: true,
        label: label,
        child: isIOS
            ? CupertinoButton(
                minimumSize: const Size(44, 44),
                padding: EdgeInsets.zero,
                focusColor: color,
                onPressed: onPressed,
                child: Icon(icon, size: 20, color: color),
              )
            : Tooltip(
                message: label,
                excludeFromSemantics: true,
                child: InkWell(
                  borderRadius: BorderRadius.circular(24),
                  focusColor: color.withValues(alpha: 0.30),
                  onTap: onPressed,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      minWidth: 48,
                      minHeight: 48,
                    ),
                    child: Center(
                      widthFactor: 1.0,
                      heightFactor: 1.0,
                      child: Icon(icon, size: 20, color: color),
                    ),
                  ),
                ),
              ),
      ),
    );
  }

  Widget _buildCloseButton(
    BuildContext context, {
    required bool isIOS,
    required Color secondaryColor,
    required Color accentColor,
  }) {
    return MergeSemantics(
      child: Semantics(
        button: true,
        label: 'Close saved spots',
        child: isIOS
            ? CupertinoButton(
                minimumSize: const Size(44, 44),
                padding: EdgeInsets.zero,
                focusColor: accentColor,
                onPressed: () => Navigator.of(context).pop(),
                child: Icon(
                  CupertinoIcons.xmark,
                  size: 18,
                  color: secondaryColor,
                ),
              )
            : Tooltip(
                message: 'Close saved spots',
                excludeFromSemantics: true,
                child: InkWell(
                  borderRadius: BorderRadius.circular(24),
                  focusColor: accentColor.withValues(alpha: 0.30),
                  onTap: () => Navigator.of(context).pop(),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      minWidth: 48,
                      minHeight: 48,
                    ),
                    child: Center(
                      widthFactor: 1.0,
                      heightFactor: 1.0,
                      child: Icon(
                        Icons.close_rounded,
                        size: 20,
                        color: secondaryColor,
                      ),
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}
