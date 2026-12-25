import 'package:bikespotnyc/core/models/secure_spot.dart';
import 'package:bikespotnyc/features/map/widgets/map_overlay_style.dart';
// ignore: deprecated_member_use
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// Secondary horizontal pill strip for filtering NYC secure parking tiers
/// (`All Secure`, `Pods`, `Garages`, `Shelters`).
class SecureTierFilterBar extends StatelessWidget {
  /// Currently selected tier, or `null` for all secure & covered parking.
  final SecurityTier? selectedTier;

  /// Invoked once when the user selects a different tier filter.
  final ValueChanged<SecurityTier?> onTierSelected;

  /// Creates a [SecureTierFilterBar].
  const SecureTierFilterBar({
    super.key,
    required this.selectedTier,
    required this.onTierSelected,
  });

  static const List<SecurityTier?> _options = <SecurityTier?>[
    null,
    SecurityTier.enclosedPod,
    SecurityTier.staffedGarage,
    SecurityTier.coveredShelter,
  ];

  @override
  Widget build(BuildContext context) {
    final isIOS = defaultTargetPlatform == TargetPlatform.iOS;
    final isDark = MapOverlayStyle.isDark(context);

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < _options.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            _TierPill(
              tier: _options[i],
              isSelected: _options[i] == selectedTier,
              isIOS: isIOS,
              isDark: isDark,
              onTap: () {
                final next = _options[i];
                if (next != selectedTier) {
                  onTierSelected(next);
                }
              },
            ),
          ],
        ],
      ),
    );
  }
}

class _TierPill extends StatelessWidget {
  final SecurityTier? tier;
  final bool isSelected;
  final bool isIOS;
  final bool isDark;
  final VoidCallback onTap;

  const _TierPill({
    required this.tier,
    required this.isSelected,
    required this.isIOS,
    required this.isDark,
    required this.onTap,
  });

  String get _label => tier?.shortLabel ?? 'All Secure';

  String get _semanticsLabel =>
      tier?.semanticsLabel ?? 'All secure and covered parking';

  IconData? _iconData() {
    switch (tier) {
      case null:
        return null;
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
    final backgroundColor = isSelected
        ? MapOverlayStyle.secureViolet
        : MapOverlayStyle.surfaceColor(isDark: isDark);
    final foregroundColor = isSelected
        ? Colors.white
        : MapOverlayStyle.foregroundColor(isDark: isDark);
    final borderColor = isSelected
        ? MapOverlayStyle.secureViolet
        : MapOverlayStyle.borderColor(isDark: isDark);
    final iconColor = isSelected
        ? Colors.white
        : (isDark
              ? MapOverlayStyle.darkSecureViolet
              : MapOverlayStyle.secureViolet);
    final iconData = _iconData();
    final focusColor = isDark
        ? MapOverlayStyle.darkForeground
        : MapOverlayStyle.secureViolet;

    final baseTextStyle = isIOS
        ? CupertinoTheme.of(context).textTheme.textStyle.copyWith(fontSize: 14)
        : (Theme.of(context).textTheme.labelLarge ??
              const TextStyle(fontSize: 13));

    final labelStyle = baseTextStyle.copyWith(
      color: foregroundColor,
      fontWeight: FontWeight.w600,
    );

    final content = ExcludeSemantics(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (iconData != null) ...[
            Icon(iconData, size: 14, color: iconColor),
            const SizedBox(width: 6),
          ],
          Text(_label, style: labelStyle),
        ],
      ),
    );

    final Widget pill = isIOS
        ? DecoratedBox(
            decoration: BoxDecoration(
              color: backgroundColor,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: borderColor, width: 1.0),
              boxShadow: MapOverlayStyle.ambientShadow(isDark: isDark),
            ),
            child: CupertinoButton(
              minimumSize: const Size(44, 44),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              borderRadius: BorderRadius.circular(22),
              focusColor: focusColor,
              onPressed: onTap,
              child: content,
            ),
          )
        : Material(
            color: backgroundColor,
            elevation: isSelected ? 2.0 : 1.0,
            shadowColor: MapOverlayStyle.materialShadowColor(isDark: isDark),
            shape: StadiumBorder(
              side: BorderSide(color: borderColor, width: 1.0),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              customBorder: const StadiumBorder(),
              focusColor: focusColor.withValues(alpha: 0.3),
              onTap: onTap,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                child: Center(
                  widthFactor: 1.0,
                  heightFactor: 1.0,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    child: content,
                  ),
                ),
              ),
            ),
          );

    return MergeSemantics(
      child: Semantics(
        button: true,
        selected: isSelected,
        label: _semanticsLabel,
        child: pill,
      ),
    );
  }
}
