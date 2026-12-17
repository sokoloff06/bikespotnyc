import 'package:bikespotnyc/core/models/parking_spot.dart';
import 'package:bikespotnyc/core/models/rack_type.dart';
import 'package:bikespotnyc/features/map/widgets/map_overlay_style.dart';
import 'package:bikespotnyc/features/spot_details/street_metadata_formatter.dart';
// ignore: deprecated_member_use
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// Non-blocking bottom sheet displaying street-level bike rack details and a
/// 1-tap directions CTA while keeping the interactive map visible behind it.
class SpotDetailsSheet extends StatelessWidget {
  /// Selected parking spot to display.
  final ParkingSpot parkingSpot;

  /// Callback invoked when the user taps the primary Navigate CTA.
  final VoidCallback onNavigatePressed;

  /// Callback invoked when the user closes or swipes down the sheet.
  final VoidCallback onClose;

  /// Optional maximum height constraint for compact viewports.
  final double? maxHeight;

  /// Creates a [SpotDetailsSheet].
  const SpotDetailsSheet({
    super.key,
    required this.parkingSpot,
    required this.onNavigatePressed,
    required this.onClose,
    this.maxHeight,
  });

  bool get _isCorral =>
      parkingSpot.rackType == RackType.bikeCorral ||
      (parkingSpot.program?.toLowerCase() == 'bike corral');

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
    final accentColor = _isCorral
        ? MapOverlayStyle.corralGreen
        : MapOverlayStyle.brandBlue;
    final dotColor = _isCorral
        ? (isDark
              ? MapOverlayStyle.darkCorralGreen
              : MapOverlayStyle.corralGreen)
        : (isDark ? MapOverlayStyle.darkAccentBlue : MapOverlayStyle.brandBlue);
    final focusColor = MapOverlayStyle.accentColor(isDark: isDark);

    final title = StreetMetadataFormatter.primaryTitle(parkingSpot);
    final crossStreets = StreetMetadataFormatter.crossStreetSubtitle(
      parkingSpot,
    );
    final neighborhoodLine = StreetMetadataFormatter.neighborhoodLine(
      parkingSpot,
    );
    final installYear = StreetMetadataFormatter.installYear(parkingSpot);
    final showSecondarySiteId = StreetMetadataFormatter.showsSecondarySiteId(
      parkingSpot,
    );

    final subtitleParts = <String>[
      if (neighborhoodLine.isNotEmpty) neighborhoodLine,
      if (showSecondarySiteId) 'Site ${parkingSpot.siteId}',
    ];
    final metadataLine = subtitleParts.join(' · ');

    final rackBadgeText = installYear != null
        ? '${parkingSpot.rackType.displayName} · Installed $installYear'
        : parkingSpot.rackType.displayName;

    final baseTextStyle = isIOS
        ? CupertinoTheme.of(context).textTheme.textStyle
        : (Theme.of(context).textTheme.bodyMedium ??
              const TextStyle(fontSize: 14));

    final titleStyle = baseTextStyle.copyWith(
      fontSize: 18,
      fontWeight: FontWeight.w700,
      color: foregroundColor,
      height: 1.2,
    );
    final badgeStyle = baseTextStyle.copyWith(
      fontSize: 13,
      fontWeight: FontWeight.w600,
      color: secondaryColor,
    );
    final metaStyle = baseTextStyle.copyWith(
      fontSize: 14,
      fontWeight: FontWeight.w400,
      color: secondaryColor,
      height: 1.3,
    );

    final fallbackBackground = isDark
        ? const Color(0xFF334155)
        : const Color(0xFFF1F5F9);
    final fallbackIconColor = secondaryColor;

    final thumbnail = ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Image.asset(
        parkingSpot.rackType.imagePath,
        width: 72,
        height: 72,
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
          return Semantics(
            container: true,
            image: true,
            label: 'Rack photo unavailable',
            child: ColoredBox(
              color: fallbackBackground,
              child: SizedBox(
                width: 72,
                height: 72,
                child: Icon(
                  isIOS ? CupertinoIcons.photo : Icons.image_not_supported,
                  size: 28,
                  color: fallbackIconColor,
                ),
              ),
            ),
          );
        },
      ),
    );

    final closeIcon = ExcludeSemantics(
      child: Icon(
        isIOS ? CupertinoIcons.xmark : Icons.close_rounded,
        size: 18,
        color: secondaryColor,
      ),
    );

    final closeButton = MergeSemantics(
      child: Semantics(
        button: true,
        label: 'Close spot details',
        child: isIOS
            ? CupertinoButton(
                minimumSize: const Size(44, 44),
                padding: EdgeInsets.zero,
                borderRadius: BorderRadius.circular(22),
                focusColor: focusColor,
                onPressed: onClose,
                child: closeIcon,
              )
            : Tooltip(
                message: 'Close spot details',
                excludeFromSemantics: true,
                child: InkWell(
                  borderRadius: BorderRadius.circular(24),
                  focusColor: focusColor.withValues(alpha: 0.36),
                  onTap: onClose,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      minWidth: 48,
                      minHeight: 48,
                    ),
                    child: Center(
                      widthFactor: 1.0,
                      heightFactor: 1.0,
                      child: closeIcon,
                    ),
                  ),
                ),
              ),
      ),
    );

    final navigateIcon = ExcludeSemantics(
      child: Icon(
        isIOS ? CupertinoIcons.location_north_fill : Icons.directions_bike,
        size: 18,
        color: Colors.white,
      ),
    );

    final navigateButton = MergeSemantics(
      child: Semantics(
        hint: 'Opens map selection for directions',
        child: SizedBox(
          width: double.infinity,
          child: isIOS
              ? CupertinoButton(
                  color: accentColor,
                  minimumSize: const Size(double.infinity, 46),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  borderRadius: BorderRadius.circular(14),
                  focusColor: isDark
                      ? MapOverlayStyle.darkForeground
                      : MapOverlayStyle.lightForeground,
                  onPressed: onNavigatePressed,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      navigateIcon,
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          'Navigate',
                          style: baseTextStyle.copyWith(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                )
              : FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: accentColor,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(double.infinity, 48),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onPressed: onNavigatePressed,
                  icon: navigateIcon,
                  label: const Text(
                    'Navigate',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                  ),
                ),
        ),
      ),
    );

    final effectiveMaxHeight =
        maxHeight ??
        (MediaQuery.sizeOf(context).height * 0.54).clamp(180.0, 440.0);

    final scrollView = SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ExcludeSemantics(
            child: Center(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: borderColor,
                  borderRadius: BorderRadius.circular(2),
                ),
                child: const SizedBox(width: 36, height: 4),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              thumbnail,
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        DecoratedBox(
                          decoration: BoxDecoration(
                            color: dotColor,
                            shape: BoxShape.circle,
                          ),
                          child: const SizedBox(width: 8, height: 8),
                        ),
                        const SizedBox(width: 6),
                        Expanded(child: Text(rackBadgeText, style: badgeStyle)),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Semantics(
                      header: true,
                      excludeSemantics: true,
                      label: title == parkingSpot.siteId
                          ? 'Site ID ${parkingSpot.siteId}'
                          : title,
                      child: Text(title, style: titleStyle),
                    ),
                    if (crossStreets != null && crossStreets.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(crossStreets, style: metaStyle),
                    ],
                    if (metadataLine.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(metadataLine, style: metaStyle),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 4),
              closeButton,
            ],
          ),
          const SizedBox(height: 14),
          navigateButton,
        ],
      ),
    );

    final sheetBody = isIOS
        ? CupertinoScrollbar(child: scrollView)
        : Scrollbar(child: scrollView);

    final decoratedCard = isIOS
        ? DecoratedBox(
            decoration: BoxDecoration(
              color: surfaceColor,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: borderColor, width: 1.0),
              boxShadow: MapOverlayStyle.ambientShadow(isDark: isDark),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: sheetBody,
            ),
          )
        : Material(
            color: surfaceColor,
            elevation: 4.0,
            shadowColor: MapOverlayStyle.materialShadowColor(isDark: isDark),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(color: borderColor, width: 1.0),
            ),
            clipBehavior: Clip.antiAlias,
            child: sheetBody,
          );

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        child: Center(
          heightFactor: 1.0,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: 500,
              maxHeight: effectiveMaxHeight,
            ),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onVerticalDragEnd: (details) {
                final velocity = details.primaryVelocity ?? 0;
                if (velocity > 250) {
                  onClose();
                }
              },
              child: Semantics(
                container: true,
                explicitChildNodes: true,
                child: decoratedCard,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
