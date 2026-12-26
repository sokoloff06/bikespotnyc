import 'package:bikespotnyc/core/models/spot_filter.dart';
import 'package:bikespotnyc/features/map/widgets/map_overlay_style.dart';
// ignore: deprecated_member_use
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// Accessible horizontal filter pill bar for toggling NYC parking spot types.
class SpotFilterBar extends StatelessWidget {
  /// Neutral slate fill for selected `All` (clears 4.5:1 AA).
  static const Color selectedAllColor = MapOverlayStyle.allSlate;

  /// Calm brand blue fill for selected `Sidewalk Racks`.
  static const Color selectedPrimaryColor = MapOverlayStyle.brandBlue;

  /// Calm sage-emerald fill for selected `Bike Corrals` (clears 4.5:1 AA).
  static const Color selectedCorralColor = MapOverlayStyle.corralGreen;

  /// High-contrast violet fill for selected `Sheltered` (clears 4.5:1 AA).
  static const Color selectedSecureColor = MapOverlayStyle.secureViolet;

  /// Warm copper fill for selected `Garages` (clears 4.5:1 AA).
  static const Color selectedGarageColor = MapOverlayStyle.garageCopper;

  /// Soft translucent light pill surface color.
  static const Color lightSurfaceColor = MapOverlayStyle.lightSurface;

  /// Light pill text color.
  static const Color lightForegroundColor = MapOverlayStyle.lightForeground;

  /// Subtle hairline border color for unselected light pills.
  static const Color lightBorderColor = MapOverlayStyle.lightBorder;

  /// Soft translucent dark pill surface color.
  static const Color darkSurfaceColor = MapOverlayStyle.darkSurface;

  /// Dark pill text color.
  static const Color darkForegroundColor = MapOverlayStyle.darkForeground;

  /// Subtle hairline border color for unselected dark pills.
  static const Color darkBorderColor = MapOverlayStyle.darkBorder;

  /// Currently selected parking spot filter.
  final SpotFilter selectedFilter;

  /// Callback invoked once when the user selects a different [SpotFilter].
  final ValueChanged<SpotFilter> onFilterSelected;

  /// Creates a [SpotFilterBar].
  const SpotFilterBar({
    super.key,
    required this.selectedFilter,
    required this.onFilterSelected,
  });

  @override
  Widget build(BuildContext context) {
    final isIOS = defaultTargetPlatform == TargetPlatform.iOS;
    final isDark = MapOverlayStyle.isDark(context);

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < SpotFilter.values.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            _SpotFilterPill(
              filter: SpotFilter.values[i],
              isSelected: SpotFilter.values[i] == selectedFilter,
              isIOS: isIOS,
              isDark: isDark,
              onTap: () {
                final filter = SpotFilter.values[i];
                if (filter != selectedFilter) {
                  onFilterSelected(filter);
                }
              },
            ),
          ],
        ],
      ),
    );
  }
}

class _SpotFilterPill extends StatelessWidget {
  final SpotFilter filter;
  final bool isSelected;
  final bool isIOS;
  final bool isDark;
  final VoidCallback onTap;

  const _SpotFilterPill({
    required this.filter,
    required this.isSelected,
    required this.isIOS,
    required this.isDark,
    required this.onTap,
  });

  Color _backgroundColor() {
    if (isSelected) {
      switch (filter) {
        case SpotFilter.all:
          return SpotFilterBar.selectedAllColor;
        case SpotFilter.shelteredOnly:
          return SpotFilterBar.selectedSecureColor;
        case SpotFilter.garagesOnly:
          return SpotFilterBar.selectedGarageColor;
        case SpotFilter.corralsOnly:
          return SpotFilterBar.selectedCorralColor;
        case SpotFilter.sidewalkRacksOnly:
          return SpotFilterBar.selectedPrimaryColor;
      }
    }
    return isDark
        ? SpotFilterBar.darkSurfaceColor
        : SpotFilterBar.lightSurfaceColor;
  }

  Color _foregroundColor() {
    if (isSelected) {
      return Colors.white;
    }
    return isDark
        ? SpotFilterBar.darkForegroundColor
        : SpotFilterBar.lightForegroundColor;
  }

  Color? _markerDotColor() {
    switch (filter) {
      case SpotFilter.all:
        return null;
      case SpotFilter.shelteredOnly:
        if (isSelected) return Colors.white;
        return isDark
            ? MapOverlayStyle.darkSecureViolet
            : MapOverlayStyle.secureViolet;
      case SpotFilter.garagesOnly:
        if (isSelected) return Colors.white;
        return isDark
            ? MapOverlayStyle.darkGarageCopper
            : MapOverlayStyle.garageCopper;
      case SpotFilter.corralsOnly:
        if (isSelected) return Colors.white;
        return isDark
            ? MapOverlayStyle.darkCorralGreen
            : MapOverlayStyle.corralGreen;
      case SpotFilter.sidewalkRacksOnly:
        if (isSelected) return Colors.white;
        return isDark
            ? MapOverlayStyle.darkAccentBlue
            : MapOverlayStyle.brandBlue;
    }
  }

  @override
  Widget build(BuildContext context) {
    final backgroundColor = _backgroundColor();
    final foregroundColor = _foregroundColor();
    final borderColor = isSelected
        ? backgroundColor
        : (isDark
              ? SpotFilterBar.darkBorderColor
              : SpotFilterBar.lightBorderColor);
    final dotColor = _markerDotColor();

    final baseTextStyle = isIOS
        ? CupertinoTheme.of(context).textTheme.textStyle.copyWith(fontSize: 15)
        : (Theme.of(context).textTheme.labelLarge ??
              const TextStyle(fontSize: 14));

    final labelStyle = baseTextStyle.copyWith(
      color: foregroundColor,
      fontWeight: FontWeight.w600,
    );

    final pillContent = ExcludeSemantics(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (filter == SpotFilter.shelteredOnly && dotColor != null) ...[
            Icon(
              isIOS ? CupertinoIcons.shield_fill : Icons.shield_rounded,
              size: 13,
              color: dotColor,
            ),
            const SizedBox(width: 6),
          ] else if (filter == SpotFilter.garagesOnly && dotColor != null) ...[
            Icon(
              isIOS
                  ? CupertinoIcons.building_2_fill
                  : Icons.local_parking_rounded,
              size: 14,
              color: dotColor,
            ),
            const SizedBox(width: 6),
          ] else if (dotColor != null) ...[
            DecoratedBox(
              decoration: BoxDecoration(
                color: dotColor,
                shape: BoxShape.circle,
              ),
              child: const SizedBox(width: 9, height: 9),
            ),
            const SizedBox(width: 8),
          ],
          Text(filter.label, style: labelStyle),
        ],
      ),
    );

    final focusColor = isDark
        ? MapOverlayStyle.darkForeground
        : (isSelected
              ? MapOverlayStyle.lightForeground
              : MapOverlayStyle.brandBlue);

    final Widget pillButton = isIOS
        ? DecoratedBox(
            decoration: BoxDecoration(
              color: backgroundColor,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: borderColor, width: 1.0),
              boxShadow: MapOverlayStyle.ambientShadow(isDark: isDark),
            ),
            child: CupertinoButton(
              minimumSize: const Size(44, 44),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              borderRadius: BorderRadius.circular(24),
              focusColor: focusColor,
              onPressed: onTap,
              child: pillContent,
            ),
          )
        : Material(
            color: backgroundColor,
            elevation: isSelected ? 2.5 : 1.5,
            shadowColor: MapOverlayStyle.materialShadowColor(isDark: isDark),
            shape: StadiumBorder(
              side: BorderSide(color: borderColor, width: 1.0),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              customBorder: const StadiumBorder(),
              focusColor: focusColor.withValues(alpha: 0.36),
              onTap: onTap,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                child: Center(
                  widthFactor: 1.0,
                  heightFactor: 1.0,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 10,
                    ),
                    child: pillContent,
                  ),
                ),
              ),
            ),
          );

    return MergeSemantics(
      child: Semantics(
        button: true,
        selected: isSelected,
        label: filter.semanticsLabel,
        child: pillButton,
      ),
    );
  }
}
