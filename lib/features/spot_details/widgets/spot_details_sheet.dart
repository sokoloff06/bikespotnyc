import 'package:bikespotnyc/core/models/parking_spot.dart';
import 'package:bikespotnyc/core/models/rack_type.dart';
import 'package:bikespotnyc/features/map/widgets/map_overlay_style.dart';
import 'package:bikespotnyc/features/spot_details/street_metadata_formatter.dart';
// ignore: deprecated_member_use
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// Non-blocking bottom sheet displaying street-level bike rack details, a
/// 1-tap directions CTA, optional Save/bookmark toggle, and pull-up expansion
/// revealing a larger photo and 1-tap Street View button.
class SpotDetailsSheet extends StatefulWidget {
  /// Selected parking spot to display.
  final ParkingSpot parkingSpot;

  /// Callback invoked when the user taps the primary Navigate CTA.
  final VoidCallback onNavigatePressed;

  /// Callback invoked when the user closes or swipes down the collapsed sheet.
  final VoidCallback onClose;

  /// Optional callback invoked when the user taps Street View in expanded mode.
  final VoidCallback? onStreetViewPressed;

  /// Whether [parkingSpot] is currently saved/bookmarked.
  final bool isSaved;

  /// Optional callback invoked when the user toggles the saved/bookmark state.
  final VoidCallback? onToggleSaved;

  /// Whether the sheet starts in its expanded (pulled-up) state.
  final bool initialExpanded;

  /// Optional maximum height constraint for compact viewports.
  final double? maxHeight;

  /// Optional compact status badge shown below metadata when collapsed.
  final Widget? collapsedStatusBadge;

  /// Optional expanded community status & NYC 311 section.
  final Widget? expandedCommunitySection;

  /// Creates a [SpotDetailsSheet].
  const SpotDetailsSheet({
    super.key,
    required this.parkingSpot,
    required this.onNavigatePressed,
    required this.onClose,
    this.onStreetViewPressed,
    this.isSaved = false,
    this.onToggleSaved,
    this.initialExpanded = false,
    this.maxHeight,
    this.collapsedStatusBadge,
    this.expandedCommunitySection,
  });

  @override
  State<SpotDetailsSheet> createState() => _SpotDetailsSheetState();
}

class _SpotDetailsSheetState extends State<SpotDetailsSheet> {
  late bool _isExpanded;
  double _cumulativeDragDy = 0.0;

  bool get _canExpand =>
      widget.onStreetViewPressed != null ||
      widget.expandedCommunitySection != null;

  bool get _isCorral =>
      widget.parkingSpot.rackType == RackType.bikeCorral ||
      (widget.parkingSpot.program?.toLowerCase() == 'bike corral');

  @override
  void initState() {
    super.initState();
    _isExpanded = widget.initialExpanded && _canExpand;
  }

  @override
  void didUpdateWidget(covariant SpotDetailsSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.parkingSpot.siteId != widget.parkingSpot.siteId) {
      _isExpanded = widget.initialExpanded && _canExpand;
      _cumulativeDragDy = 0.0;
    } else if (!_canExpand && _isExpanded) {
      _isExpanded = false;
    }
  }

  void _toggleExpanded() {
    if (!_canExpand) return;
    setState(() {
      _isExpanded = !_isExpanded;
    });
  }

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

    if (_canExpand && !_isExpanded && (velocity < -200 || dragDy < -28)) {
      setState(() {
        _isExpanded = true;
      });
      return;
    }

    if (velocity > 250 || dragDy > 56) {
      if (_isExpanded) {
        setState(() {
          _isExpanded = false;
        });
      } else {
        widget.onClose();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isIOS = defaultTargetPlatform == TargetPlatform.iOS;
    final isDark = MapOverlayStyle.isDark(context);
    final spot = widget.parkingSpot;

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

    final title = StreetMetadataFormatter.primaryTitle(spot);
    final crossStreets = StreetMetadataFormatter.crossStreetSubtitle(spot);
    final neighborhoodLine = StreetMetadataFormatter.neighborhoodLine(spot);
    final installYear = StreetMetadataFormatter.installYear(spot);
    final showSecondarySiteId = StreetMetadataFormatter.showsSecondarySiteId(
      spot,
    );

    final subtitleParts = <String>[
      if (neighborhoodLine.isNotEmpty) neighborhoodLine,
      if (showSecondarySiteId) 'Site ${spot.siteId}',
    ];
    final metadataLine = subtitleParts.join(' · ');

    final rackBadgeText = installYear != null
        ? '${spot.rackType.displayName} · Installed $installYear'
        : spot.rackType.displayName;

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
    final handleLabelStyle = baseTextStyle.copyWith(
      fontSize: 12,
      fontWeight: FontWeight.w600,
      color: secondaryColor,
    );

    final fallbackBackground = isDark
        ? const Color(0xFF334155)
        : const Color(0xFFF1F5F9);
    final fallbackIconColor = secondaryColor;

    final thumbnail = ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Image.asset(
        spot.rackType.imagePath,
        width: 72,
        height: 72,
        fit: BoxFit.cover,
        excludeFromSemantics: true,
        frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
          return Semantics(
            container: true,
            image: true,
            label: '${spot.rackType.displayName} bicycle rack photo',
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

    final expandedPhoto = ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Image.asset(
        spot.rackType.imagePath,
        width: double.infinity,
        height: 148,
        fit: BoxFit.cover,
        excludeFromSemantics: true,
        frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
          return Semantics(
            container: true,
            image: true,
            label: '${spot.rackType.displayName} bicycle rack preview photo',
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
                width: double.infinity,
                height: 120,
                child: Icon(
                  isIOS ? CupertinoIcons.photo : Icons.image_not_supported,
                  size: 40,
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
                onPressed: widget.onClose,
                child: closeIcon,
              )
            : Tooltip(
                message: 'Close spot details',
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

    final Widget? saveButton = widget.onToggleSaved == null
        ? null
        : _buildSaveButton(
            isIOS: isIOS,
            isDark: isDark,
            foregroundColor: foregroundColor,
            borderColor: borderColor,
            focusColor: focusColor,
          );

    final Widget actionRow = saveButton == null
        ? navigateButton
        : Row(
            children: [
              Expanded(child: navigateButton),
              const SizedBox(width: 10),
              saveButton,
            ],
          );

    final Widget? streetViewButton = widget.onStreetViewPressed == null
        ? null
        : _buildStreetViewButton(
            isIOS: isIOS,
            isDark: isDark,
            title: title,
            foregroundColor: foregroundColor,
            borderColor: borderColor,
            focusColor: focusColor,
            baseTextStyle: baseTextStyle,
          );

    final Widget topHandle = _canExpand
        ? _buildExpandHandle(
            isIOS: isIOS,
            borderColor: borderColor,
            secondaryColor: secondaryColor,
            focusColor: focusColor,
            labelStyle: handleLabelStyle,
          )
        : ExcludeSemantics(
            child: Padding(
              padding: const EdgeInsets.only(top: 6, bottom: 8),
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
          );

    final screenHeight = MediaQuery.sizeOf(context).height;
    final defaultMaxHeight = _isExpanded
        ? (screenHeight * 0.74).clamp(220.0, 560.0)
        : (screenHeight * 0.54).clamp(180.0, 440.0);
    final effectiveMaxHeight = widget.maxHeight ?? defaultMaxHeight;

    final coordsText =
        '${spot.latitude.toStringAsFixed(5)}, ${spot.longitude.toStringAsFixed(5)}';
    final programText = spot.program != null && spot.program!.trim().isNotEmpty
        ? 'Program: ${spot.program}'
        : null;

    final scrollView = SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (!_isExpanded) ...[
                thumbnail,
                const SizedBox(width: 12),
              ],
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
                      label: title == spot.siteId
                          ? 'Site ID ${spot.siteId}'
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
          if (widget.collapsedStatusBadge != null) ...[
            const SizedBox(height: 8),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: widget.collapsedStatusBadge!,
            ),
          ],
          AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: _isExpanded &&
                    (streetViewButton != null ||
                        widget.expandedCommunitySection != null)
                ? Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (streetViewButton != null) ...[
                          expandedPhoto,
                          const SizedBox(height: 10),
                          if (programText != null)
                            Text(programText, style: metaStyle),
                          Text('Coordinates: $coordsText', style: metaStyle),
                          const SizedBox(height: 12),
                          streetViewButton,
                        ],
                        if (widget.expandedCommunitySection != null)
                          widget.expandedCommunitySection!,
                      ],
                    ),
                  )
                : const SizedBox.shrink(),
          ),
        ],
      ),
    );

    final topHandleWidget = Padding(
      padding: EdgeInsets.fromLTRB(16, _canExpand ? 2 : 4, 16, 0),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onVerticalDragStart: _handleVerticalDragStart,
        onVerticalDragUpdate: _handleVerticalDragUpdate,
        onVerticalDragEnd: _handleVerticalDragEnd,
        child: topHandle,
      ),
    );

    final Widget sheetBody;
    if (effectiveMaxHeight < 260) {
      final compactScroll = SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            topHandleWidget,
            scrollView,
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
              child: actionRow,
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
          topHandleWidget,
          Flexible(
            child: isIOS
                ? CupertinoScrollbar(child: scrollView)
                : Scrollbar(child: scrollView),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
            child: actionRow,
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

  Widget _buildExpandHandle({
    required bool isIOS,
    required Color borderColor,
    required Color secondaryColor,
    required Color focusColor,
    required TextStyle labelStyle,
  }) {
    final hasStreetView = widget.onStreetViewPressed != null;
    final hasCommunity = widget.expandedCommunitySection != null;
    final label = _isExpanded
        ? 'Collapse spot details'
        : (hasStreetView && hasCommunity
              ? 'Expand spot details for Street View and community status'
              : (hasCommunity
                    ? 'Expand spot details for community status and NYC 311'
                    : 'Expand spot details for Street View'));
    final caption = _isExpanded
        ? 'Less details'
        : (hasStreetView && hasCommunity
              ? 'Pull up for Street View & status'
              : (hasCommunity
                    ? 'Pull up for status & NYC 311'
                    : 'Pull up for Street View'));
    final chevron = isIOS
        ? (_isExpanded
              ? CupertinoIcons.chevron_down
              : CupertinoIcons.chevron_up)
        : (_isExpanded
              ? Icons.keyboard_arrow_down_rounded
              : Icons.keyboard_arrow_up_rounded);

    final inner = ExcludeSemantics(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              color: borderColor,
              borderRadius: BorderRadius.circular(2),
            ),
            child: const SizedBox(width: 36, height: 4),
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  caption,
                  style: labelStyle,
                  textAlign: TextAlign.center,
                ),
              ),
              const SizedBox(width: 4),
              Icon(chevron, size: 16, color: secondaryColor),
            ],
          ),
        ],
      ),
    );

    return MergeSemantics(
      child: Semantics(
        button: true,
        expanded: _isExpanded,
        label: label,
        child: isIOS
          ? CupertinoButton(
              minimumSize: const Size(double.infinity, 44),
              padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
              borderRadius: BorderRadius.circular(12),
              focusColor: focusColor,
              onPressed: _toggleExpanded,
              child: inner,
            )
          : InkWell(
              borderRadius: BorderRadius.circular(12),
              focusColor: focusColor.withValues(alpha: 0.25),
              onTap: _toggleExpanded,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Center(
                  heightFactor: 1.0,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: 6,
                      horizontal: 8,
                    ),
                    child: inner,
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

  Widget _buildStreetViewButton({
    required bool isIOS,
    required bool isDark,
    required String title,
    required Color foregroundColor,
    required Color borderColor,
    required Color focusColor,
    required TextStyle baseTextStyle,
  }) {
    final iconColor = MapOverlayStyle.accentColor(isDark: isDark);
    final buttonBorder = isDark
        ? const Color(0xFF64748B)
        : const Color(0xFF94A3B8);

    final icon = ExcludeSemantics(
      child: Icon(
        isIOS ? CupertinoIcons.eye_fill : Icons.streetview_rounded,
        size: 18,
        color: iconColor,
      ),
    );

    return MergeSemantics(
      child: Semantics(
        button: true,
        label: 'Open Street View for $title',
        hint: 'Opens street-level imagery in an external map app',
        child: SizedBox(
        width: double.infinity,
        child: isIOS
            ? DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: buttonBorder, width: 1.0),
                ),
                child: CupertinoButton(
                  minimumSize: const Size(double.infinity, 46),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 11,
                  ),
                  borderRadius: BorderRadius.circular(14),
                  focusColor: focusColor,
                  onPressed: widget.onStreetViewPressed,
                  child: ExcludeSemantics(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        icon,
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            'Street View',
                            style: baseTextStyle.copyWith(
                              color: foregroundColor,
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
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
                    horizontal: 16,
                    vertical: 11,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                onPressed: widget.onStreetViewPressed,
                icon: icon,
                label: const ExcludeSemantics(
                  child: Text(
                    'Street View',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
      ),
      ),
    );
  }
}
