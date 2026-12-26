import 'package:bikespotnyc/core/models/secure_spot.dart';
import 'package:bikespotnyc/features/map/widgets/map_overlay_style.dart';
// ignore: deprecated_member_use
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// Non-blocking bottom sheet displaying details for a NYC secure or covered
/// bicycle parking location (enclosed pod, staffed garage, or DOT shelter).
class SecureSpotDetailsSheet extends StatefulWidget {
  /// Selected secure parking location.
  final SecureSpot secureSpot;

  /// Invoked when the user taps the primary Navigate CTA.
  final VoidCallback onNavigatePressed;

  /// Invoked when the user closes or swipes down the sheet.
  final VoidCallback onClose;

  /// Optional callback invoked when the user taps Street View.
  final VoidCallback? onStreetViewPressed;

  /// Optional callback invoked when the user taps the provider app/info link.
  final VoidCallback? onOpenBookingPressed;

  /// Whether this secure spot is currently saved/bookmarked.
  final bool isSaved;

  /// Optional callback invoked when the user toggles the saved/bookmark state.
  final VoidCallback? onToggleSaved;

  /// Optional maximum height constraint for compact viewports.
  final double? maxHeight;

  /// Creates a [SecureSpotDetailsSheet].
  const SecureSpotDetailsSheet({
    super.key,
    required this.secureSpot,
    required this.onNavigatePressed,
    required this.onClose,
    this.onStreetViewPressed,
    this.onOpenBookingPressed,
    this.isSaved = false,
    this.onToggleSaved,
    this.maxHeight,
  });

  @override
  State<SecureSpotDetailsSheet> createState() => _SecureSpotDetailsSheetState();
}

class _SecureSpotDetailsSheetState extends State<SecureSpotDetailsSheet> {
  double _cumulativeDragDy = 0.0;

  void _handleVerticalDragStart(DragStartDetails details) {
    _cumulativeDragDy = 0.0;
  }

  void _handleVerticalDragUpdate(DragUpdateDetails details) {
    _cumulativeDragDy += details.primaryDelta ?? 0.0;
  }

  void _handleVerticalDragEnd(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0.0;
    final dragDy = _cumulativeDragDy;
    _cumulativeDragDy = 0.0;

    if (velocity > 250 || dragDy > 56) {
      widget.onClose();
    }
  }

  IconData _tierIcon(SecurityTier tier, {required bool isIOS}) {
    switch (tier) {
      case SecurityTier.enclosedPod:
        return isIOS ? CupertinoIcons.lock_shield_fill : Icons.shield_rounded;
      case SecurityTier.staffedGarage:
        return isIOS
            ? CupertinoIcons.building_2_fill
            : Icons.local_parking_rounded;
      case SecurityTier.coveredShelter:
        return isIOS ? CupertinoIcons.umbrella_fill : Icons.roofing_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isIOS = defaultTargetPlatform == TargetPlatform.iOS;
    final isDark = MapOverlayStyle.isDark(context);
    final spot = widget.secureSpot;

    final surfaceColor = MapOverlayStyle.surfaceColor(isDark: isDark);
    final foregroundColor = MapOverlayStyle.foregroundColor(isDark: isDark);
    final secondaryColor = MapOverlayStyle.secondaryForegroundColor(
      isDark: isDark,
    );
    final borderColor = MapOverlayStyle.borderColor(isDark: isDark);
    final isGarage = spot.securityTier == SecurityTier.staffedGarage;
    final accentFill = isGarage
        ? MapOverlayStyle.garageCopper
        : MapOverlayStyle.secureViolet;
    final accentFg = isGarage
        ? (isDark
              ? MapOverlayStyle.darkGarageCopper
              : MapOverlayStyle.garageCopper)
        : (isDark
              ? MapOverlayStyle.darkSecureViolet
              : MapOverlayStyle.secureViolet);
    final focusColor = isDark ? MapOverlayStyle.darkForeground : accentFill;

    final chipBg = isGarage
        ? (isDark ? const Color(0xFF431407) : const Color(0xFFFFF7ED))
        : (isDark ? const Color(0xFF312E81) : const Color(0xFFF5F3FF));
    final chipBorder = isGarage
        ? (isDark ? const Color(0xFFEA580C) : const Color(0xFFFED7AA))
        : (isDark ? const Color(0xFF6366F1) : const Color(0xFFDDD6FE));
    final chipFg = isGarage
        ? (isDark ? const Color(0xFFFFEDD5) : const Color(0xFF7C2D12))
        : (isDark ? const Color(0xFFEDE9FE) : const Color(0xFF4C1D95));

    final caveatBg = isDark ? const Color(0xFF3B2F13) : const Color(0xFFFFFBEB);
    final caveatBorder = isDark
        ? const Color(0xFFB45309)
        : const Color(0xFFFDE68A);
    final caveatFg = isDark ? const Color(0xFFFEF3C7) : const Color(0xFF78350F);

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
      fontWeight: FontWeight.w700,
      color: accentFg,
    );
    final metaStyle = baseTextStyle.copyWith(
      fontSize: 14,
      fontWeight: FontWeight.w400,
      color: secondaryColor,
      height: 1.3,
    );
    final chipTextStyle = baseTextStyle.copyWith(
      fontSize: 12,
      fontWeight: FontWeight.w600,
      color: chipFg,
    );

    final locationLine = <String>[
      if (spot.neighborhood != null && spot.neighborhood!.isNotEmpty)
        spot.neighborhood!,
      if (spot.borough != null && spot.borough!.isNotEmpty) spot.borough!,
    ].join(', ');

    final ebikeLabel = switch (spot.ebikeAllowed) {
      true => 'E-bikes allowed',
      false => 'No e-bikes',
      null => 'Verify e-bike policy',
    };

    final chips = <String>[
      if (spot.capacity != null && spot.capacity! > 0)
        '${spot.capacity} bike spots',
      if (spot.hours != null && spot.hours!.isNotEmpty) spot.hours!,
      if (spot.priceSummary != null && spot.priceSummary!.isNotEmpty)
        spot.priceSummary!,
      ebikeLabel,
      if (spot.chargingAvailable) 'Charging available',
    ];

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
        label: 'Close secure parking details',
        child: isIOS
            ? CupertinoButton(
                minimumSize: const Size(44, 44),
                padding: EdgeInsets.zero,
                borderRadius: BorderRadius.circular(22),
                focusColor: focusColor,
                onPressed: widget.onClose,
                child: closeIcon,
              )
            : Tooltip(
                message: 'Close secure parking details',
                excludeFromSemantics: true,
                child: InkWell(
                  borderRadius: BorderRadius.circular(24),
                  focusColor: focusColor.withValues(alpha: 0.36),
                  onTap: widget.onClose,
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
                  color: accentFill,
                  minimumSize: const Size(double.infinity, 46),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  borderRadius: BorderRadius.circular(14),
                  focusColor: focusColor,
                  onPressed: widget.onNavigatePressed,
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
                    backgroundColor: accentFill,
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
                  onPressed: widget.onNavigatePressed,
                  icon: navigateIcon,
                  label: const Text(
                    'Navigate',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                  ),
                ),
        ),
      ),
    );

    final saveButton = widget.onToggleSaved == null
        ? null
        : _buildSaveButton(
            isIOS: isIOS,
            isDark: isDark,
            foregroundColor: foregroundColor,
            borderColor: borderColor,
            focusColor: focusColor,
          );

    final primaryActionRow = saveButton == null
        ? navigateButton
        : Row(
            children: [
              Expanded(child: navigateButton),
              const SizedBox(width: 10),
              saveButton,
            ],
          );

    final secondaryButtons = <Widget>[
      if (widget.onOpenBookingPressed != null && spot.bookingUrl != null)
        _buildSecondaryButton(
          isIOS: isIOS,
          isDark: isDark,
          icon: isIOS
              ? CupertinoIcons.arrow_up_right_square
              : Icons.open_in_new_rounded,
          label: 'Open Provider App / Info',
          semanticsLabel: 'Open ${spot.operator} app or info page',
          foregroundColor: foregroundColor,
          iconColor: accentFg,
          focusColor: focusColor,
          baseTextStyle: baseTextStyle,
          onPressed: widget.onOpenBookingPressed!,
        ),
      if (widget.onStreetViewPressed != null)
        _buildSecondaryButton(
          isIOS: isIOS,
          isDark: isDark,
          icon: isIOS ? CupertinoIcons.eye_fill : Icons.streetview_rounded,
          label: 'Street View',
          semanticsLabel: 'Open Street View for ${spot.name}',
          foregroundColor: foregroundColor,
          iconColor: accentFg,
          focusColor: focusColor,
          baseTextStyle: baseTextStyle,
          onPressed: widget.onStreetViewPressed!,
        ),
    ];

    final screenHeight = MediaQuery.sizeOf(context).height;
    final defaultMaxHeight = (screenHeight * 0.66).clamp(200.0, 520.0);
    final effectiveMaxHeight = widget.maxHeight ?? defaultMaxHeight;

    final topHandle = GestureDetector(
      key: const ValueKey('secureDetailsDragHandle'),
      behavior: HitTestBehavior.opaque,
      onVerticalDragStart: _handleVerticalDragStart,
      onVerticalDragUpdate: _handleVerticalDragUpdate,
      onVerticalDragEnd: _handleVerticalDragEnd,
      child: ExcludeSemantics(
        child: Padding(
          padding: const EdgeInsets.only(top: 10, bottom: 10),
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
      ),
    );

    final contentColumn = Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        ExcludeSemantics(
                          child: Icon(
                            _tierIcon(spot.securityTier, isIOS: isIOS),
                            size: 15,
                            color: accentFg,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            '${spot.securityTier.label} · ${spot.operator}',
                            style: badgeStyle,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Semantics(
                      header: true,
                      excludeSemantics: true,
                      label:
                          '${spot.name}, ${spot.securityTier.label} by ${spot.operator}',
                      child: Text(spot.name, style: titleStyle),
                    ),
                    if (spot.address.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(spot.address, style: metaStyle),
                    ],
                    if (locationLine.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(locationLine, style: metaStyle),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 4),
              closeButton,
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final chip in chips)
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: chipBg,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: chipBorder, width: 1.0),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 5,
                    ),
                    child: Text(chip, style: chipTextStyle),
                  ),
                ),
            ],
          ),
          if (spot.securityTier == SecurityTier.staffedGarage) ...[
            const SizedBox(height: 10),
            DecoratedBox(
              decoration: BoxDecoration(
                color: caveatBg,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: caveatBorder, width: 1.0),
              ),
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'NYC Local Law 51 (§ 20-327.1) licensed garage. Verify bike access, rate & e-bike policy before arrival.',
                      style: baseTextStyle.copyWith(
                        fontSize: 12.5,
                        color: caveatFg,
                        height: 1.3,
                      ),
                    ),
                    if (spot.contactPhone != null &&
                        spot.contactPhone!.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        'Phone: ${spot.contactPhone}',
                        style: baseTextStyle.copyWith(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: caveatFg,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
          if (secondaryButtons.isNotEmpty) ...[
            const SizedBox(height: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < secondaryButtons.length; i++) ...[
                  if (i > 0) const SizedBox(height: 8),
                  secondaryButtons[i],
                ],
              ],
            ),
          ],
        ],
      ),
    );

    final scrollView = SingleChildScrollView(child: contentColumn);

    final Widget sheetBody;
    if (effectiveMaxHeight < 260) {
      final compactScroll = SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            topHandle,
            contentColumn,
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
              child: primaryActionRow,
            ),
          ],
        ),
      );
      sheetBody = isIOS
          ? CupertinoScrollbar(child: compactScroll)
          : Scrollbar(child: compactScroll);
    } else {
      sheetBody = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          topHandle,
          Flexible(
            child: isIOS
                ? CupertinoScrollbar(child: scrollView)
                : Scrollbar(child: scrollView),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
            child: primaryActionRow,
          ),
        ],
      );
    }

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
              onVerticalDragStart: _handleVerticalDragStart,
              onVerticalDragUpdate: _handleVerticalDragUpdate,
              onVerticalDragEnd: _handleVerticalDragEnd,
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

  Widget _buildSaveButton({
    required bool isIOS,
    required bool isDark,
    required Color foregroundColor,
    required Color borderColor,
    required Color focusColor,
  }) {
    final activeColor = isDark
        ? const Color(0xFFFBBF24)
        : const Color(0xFFB45309);
    final bgColor = widget.isSaved
        ? (isDark ? const Color(0xFF451A03) : const Color(0xFFFEF3C7))
        : (isDark ? const Color(0xFF0F172A) : Colors.white);
    final strokeColor = widget.isSaved ? activeColor : borderColor;
    final iconColor = widget.isSaved ? activeColor : foregroundColor;
    final label = widget.isSaved ? 'Remove saved spot' : 'Save parking spot';
    final iconData = isIOS
        ? (widget.isSaved
              ? CupertinoIcons.bookmark_fill
              : CupertinoIcons.bookmark)
        : (widget.isSaved
              ? Icons.bookmark_rounded
              : Icons.bookmark_border_rounded);

    return MergeSemantics(
      child: Semantics(
        button: true,
        label: label,
        child: isIOS
            ? DecoratedBox(
                decoration: BoxDecoration(
                  color: bgColor,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: strokeColor, width: 1.0),
                ),
                child: CupertinoButton(
                  minimumSize: const Size(46, 46),
                  padding: EdgeInsets.zero,
                  borderRadius: BorderRadius.circular(14),
                  focusColor: focusColor,
                  onPressed: widget.onToggleSaved,
                  child: Icon(iconData, size: 22, color: iconColor),
                ),
              )
            : Tooltip(
                message: label,
                excludeFromSemantics: true,
                child: Material(
                  color: bgColor,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: BorderSide(color: strokeColor, width: 1.0),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    focusColor: focusColor.withValues(alpha: 0.3),
                    onTap: widget.onToggleSaved,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        minWidth: 48,
                        minHeight: 48,
                      ),
                      child: Center(
                        widthFactor: 1.0,
                        heightFactor: 1.0,
                        child: Icon(iconData, size: 22, color: iconColor),
                      ),
                    ),
                  ),
                ),
              ),
      ),
    );
  }

  Widget _buildSecondaryButton({
    required bool isIOS,
    required bool isDark,
    required IconData icon,
    required String label,
    required String semanticsLabel,
    required Color foregroundColor,
    required Color iconColor,
    required Color focusColor,
    required TextStyle baseTextStyle,
    required VoidCallback onPressed,
  }) {
    final buttonBorder = isDark
        ? const Color(0xFF64748B)
        : const Color(0xFF94A3B8);

    final iconWidget = ExcludeSemantics(
      child: Icon(icon, size: 18, color: iconColor),
    );

    return MergeSemantics(
      child: Semantics(
        button: true,
        label: semanticsLabel,
        child: SizedBox(
          width: double.infinity,
          child: isIOS
              ? DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: buttonBorder, width: 1.0),
                  ),
                  child: CupertinoButton(
                    minimumSize: const Size(double.infinity, 44),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    borderRadius: BorderRadius.circular(14),
                    focusColor: focusColor,
                    onPressed: onPressed,
                    child: ExcludeSemantics(
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          iconWidget,
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              label,
                              style: baseTextStyle.copyWith(
                                color: foregroundColor,
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              : OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: foregroundColor,
                    side: BorderSide(color: buttonBorder, width: 1.0),
                    minimumSize: const Size(double.infinity, 48),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onPressed: onPressed,
                  icon: iconWidget,
                  label: ExcludeSemantics(
                    child: Text(
                      label,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
        ),
      ),
    );
  }
}
