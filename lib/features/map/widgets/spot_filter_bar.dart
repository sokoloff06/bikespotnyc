import 'package:bikespotnyc/core/models/spot_filter.dart';
// ignore: deprecated_member_use
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// Accessible horizontal filter pill bar for toggling NYC parking spot types.
class SpotFilterBar extends StatelessWidget {
  /// High-contrast primary brand fill for selected `All` and `Sidewalk Racks`.
  static const Color selectedPrimaryColor = Color(0xFF0056B3);

  /// High-contrast emerald fill for selected `Bike Corrals` (clears 4.5:1 AA).
  static const Color selectedCorralColor = Color(0xFF006B47);

  /// Unselected light pill surface color.
  static const Color lightSurfaceColor = Color(0xFFFFFFFF);

  /// Unselected light pill text and border color.
  static const Color lightForegroundColor = Color(0xFF111827);

  /// Unselected dark pill surface color.
  static const Color darkSurfaceColor = Color(0xFF1C1C1E);

  /// Unselected dark pill text and border color.
  static const Color darkForegroundColor = Color(0xFFF9FAFB);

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
    final brightness = isIOS
        ? (CupertinoTheme.maybeBrightnessOf(context) ??
              Theme.of(context).brightness)
        : Theme.of(context).brightness;
    final isDark = brightness == Brightness.dark;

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
      return filter == SpotFilter.corralsOnly
          ? SpotFilterBar.selectedCorralColor
          : SpotFilterBar.selectedPrimaryColor;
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
      case SpotFilter.corralsOnly:
        if (isSelected) return Colors.white;
        return isDark ? const Color(0xFF34D399) : const Color(0xFF007A52);
      case SpotFilter.sidewalkRacksOnly:
        if (isSelected) return Colors.white;
        return isDark ? const Color(0xFF66B2FF) : const Color(0xFF0056B3);
    }
  }

  @override
  Widget build(BuildContext context) {
    final backgroundColor = _backgroundColor();
    final foregroundColor = _foregroundColor();
    final borderColor = isSelected ? backgroundColor : foregroundColor;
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
          if (dotColor != null) ...[
            DecoratedBox(
              decoration: BoxDecoration(
                color: dotColor,
                shape: BoxShape.circle,
              ),
              child: const SizedBox(width: 10, height: 10),
            ),
            const SizedBox(width: 8),
          ],
          Text(filter.label, style: labelStyle),
        ],
      ),
    );

    final focusColor = isDark
        ? const Color(0xFFF9FAFB)
        : (isSelected ? const Color(0xFF111827) : const Color(0xFF0056B3));

    final Widget pillButton = isIOS
        ? DecoratedBox(
            decoration: BoxDecoration(
              color: backgroundColor,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: borderColor, width: 1.0),
              boxShadow: [
                BoxShadow(
                  color: CupertinoColors.black.withValues(alpha: 0.14),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ],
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
            elevation: isSelected ? 3.0 : 2.0,
            shadowColor: Colors.black.withValues(alpha: 0.25),
            shape: StadiumBorder(
              side: BorderSide(color: borderColor, width: 1.0),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              customBorder: const StadiumBorder(),
              focusColor: focusColor.withValues(alpha: 0.24),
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
