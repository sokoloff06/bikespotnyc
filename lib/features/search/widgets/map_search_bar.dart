import 'package:bikespotnyc/features/map/widgets/map_overlay_style.dart';
// ignore: deprecated_member_use
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// Compact pill-shaped search bar floating over the map, plus optional saved
/// spots counter pill.
class MapSearchBar extends StatelessWidget {
  /// Currently selected destination label, or `null` when none is active.
  final String? activeDestinationTitle;

  /// Invoked when the user taps the search bar to open [DestinationSearchSheet].
  final VoidCallback onTapSearch;

  /// Invoked when the user taps the clear button on an active destination.
  final VoidCallback? onClearDestination;

  /// Compact pill layout used inside short/landscape viewports (`height < 520`).
  final bool compact;

  /// Creates a [MapSearchBar].
  const MapSearchBar({
    super.key,
    this.activeDestinationTitle,
    required this.onTapSearch,
    this.onClearDestination,
    this.compact = false,
  });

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

    final hasActive =
        activeDestinationTitle != null &&
        activeDestinationTitle!.trim().isNotEmpty;
    final displayText = hasActive
        ? activeDestinationTitle!.trim()
        : (compact ? 'Search' : 'Search destination or paste link');

    final baseTextStyle = isIOS
        ? CupertinoTheme.of(context).textTheme.textStyle.copyWith(fontSize: 15)
        : (Theme.of(context).textTheme.bodyMedium ??
              const TextStyle(fontSize: 14));

    final labelStyle = baseTextStyle.copyWith(
      color: hasActive ? foregroundColor : secondaryColor,
      fontWeight: hasActive ? FontWeight.w600 : FontWeight.w500,
    );

    final iconData = isIOS ? CupertinoIcons.search : Icons.search_rounded;

    final searchTapContent = ExcludeSemantics(
      child: Row(
        mainAxisSize: compact ? MainAxisSize.min : MainAxisSize.max,
        children: [
          Icon(iconData, size: 18, color: accentColor),
          const SizedBox(width: 8),
          if (compact)
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 160),
              child: Text(
                displayText,
                style: labelStyle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            )
          else
            Expanded(
              child: Text(
                displayText,
                style: labelStyle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
        ],
      ),
    );

    final Widget searchTrigger = MergeSemantics(
      child: Semantics(
        button: true,
        label: hasActive
            ? 'Destination: ${activeDestinationTitle!.trim()}. Tap to change'
            : 'Search destination or paste map link',
        child: isIOS
          ? CupertinoButton(
              minimumSize: const Size(44, 44),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              borderRadius: BorderRadius.circular(24),
              focusColor: accentColor,
              onPressed: onTapSearch,
              child: searchTapContent,
            )
          : InkWell(
              borderRadius: BorderRadius.circular(24),
              focusColor: accentColor.withValues(alpha: 0.25),
              onTap: onTapSearch,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    widthFactor: compact ? 1.0 : null,
                    child: searchTapContent,
                  ),
                ),
              ),
            ),
      ),
    );

    final Widget? clearButton = hasActive && onClearDestination != null
        ? MergeSemantics(
            child: Semantics(
              button: true,
              label: 'Clear destination',
              child: isIOS
                  ? CupertinoButton(
                      minimumSize: const Size(44, 44),
                      padding: EdgeInsets.zero,
                      borderRadius: BorderRadius.circular(22),
                      focusColor: accentColor,
                      onPressed: onClearDestination,
                      child: Icon(
                        CupertinoIcons.xmark_circle_fill,
                        size: 18,
                        color: secondaryColor,
                      ),
                    )
                  : Tooltip(
                      message: 'Clear destination',
                      excludeFromSemantics: true,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(24),
                        focusColor: accentColor.withValues(alpha: 0.30),
                        onTap: onClearDestination,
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
                              size: 18,
                              color: secondaryColor,
                            ),
                          ),
                        ),
                      ),
                    ),
            ),
          )
        : null;

    final inner = Row(
      mainAxisSize: compact ? MainAxisSize.min : MainAxisSize.max,
      children: [
        if (compact) searchTrigger else Expanded(child: searchTrigger),
        ?clearButton,
      ],
    );

    if (isIOS) {
      return DecoratedBox(
        decoration: BoxDecoration(
          color: surfaceColor,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: borderColor, width: 1.0),
          boxShadow: MapOverlayStyle.ambientShadow(isDark: isDark),
        ),
        child: inner,
      );
    }

    return Material(
      color: surfaceColor,
      elevation: 2.0,
      shadowColor: MapOverlayStyle.materialShadowColor(isDark: isDark),
      shape: StadiumBorder(side: BorderSide(color: borderColor, width: 1.0)),
      clipBehavior: Clip.antiAlias,
      child: inner,
    );
  }
}

/// Compact pill button opening the Saved Spots sheet.
class SavedSpotsPillButton extends StatelessWidget {
  /// Current number of saved parking spots.
  final int count;

  /// Callback invoked when tapped.
  final VoidCallback onPressed;

  /// Creates a [SavedSpotsPillButton].
  const SavedSpotsPillButton({
    super.key,
    required this.count,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final isIOS = defaultTargetPlatform == TargetPlatform.iOS;
    final isDark = MapOverlayStyle.isDark(context);
    final surfaceColor = MapOverlayStyle.surfaceColor(isDark: isDark);
    final borderColor = MapOverlayStyle.borderColor(isDark: isDark);
    final foregroundColor = MapOverlayStyle.foregroundColor(isDark: isDark);
    final savedAccent = isDark
        ? const Color(0xFFFBBF24)
        : const Color(0xFFB45309);
    final iconColor = count > 0 ? savedAccent : foregroundColor;
    final semanticsLabel = count > 0
        ? 'Saved spots, $count saved'
        : 'Saved spots';

    final iconData = isIOS
        ? (count > 0 ? CupertinoIcons.bookmark_fill : CupertinoIcons.bookmark)
        : (count > 0 ? Icons.bookmark_rounded : Icons.bookmark_border_rounded);

    final content = ExcludeSemantics(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(iconData, size: 18, color: iconColor),
          if (count > 0) ...[
            const SizedBox(width: 4),
            Text(
              count.toString(),
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: foregroundColor,
              ),
            ),
          ],
        ],
      ),
    );

    return MergeSemantics(
      child: Semantics(
        button: true,
        label: semanticsLabel,
        child: isIOS
            ? DecoratedBox(
                decoration: BoxDecoration(
                  color: surfaceColor,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: borderColor, width: 1.0),
                  boxShadow: MapOverlayStyle.ambientShadow(isDark: isDark),
                ),
                child: CupertinoButton(
                  minimumSize: const Size(44, 44),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  borderRadius: BorderRadius.circular(24),
                  focusColor: iconColor,
                  onPressed: onPressed,
                  child: content,
                ),
              )
            : Tooltip(
                message: semanticsLabel,
                excludeFromSemantics: true,
                child: Material(
                  color: surfaceColor,
                  elevation: 2.0,
                  shadowColor: MapOverlayStyle.materialShadowColor(
                    isDark: isDark,
                  ),
                  shape: StadiumBorder(
                    side: BorderSide(color: borderColor, width: 1.0),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    customBorder: const StadiumBorder(),
                    focusColor: iconColor.withValues(alpha: 0.30),
                    onTap: onPressed,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        minWidth: 48,
                        minHeight: 48,
                      ),
                      child: Center(
                        widthFactor: 1.0,
                        heightFactor: 1.0,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: content,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}
