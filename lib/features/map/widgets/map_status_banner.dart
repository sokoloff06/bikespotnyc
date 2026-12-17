import 'package:bikespotnyc/features/map/widgets/map_overlay_style.dart';
// ignore: deprecated_member_use
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// Accessible live-region banner for map location and filter status feedback.
class MapStatusBanner extends StatelessWidget {
  /// Soft translucent light banner surface color.
  static const Color lightSurfaceColor = MapOverlayStyle.lightSurface;

  /// Light banner text and icon color.
  static const Color lightForegroundColor = MapOverlayStyle.lightForeground;

  /// Subtle light banner hairline border color.
  static const Color lightBorderColor = MapOverlayStyle.lightBorder;

  /// Soft translucent dark banner surface color.
  static const Color darkSurfaceColor = MapOverlayStyle.darkSurface;

  /// Dark banner text and icon color.
  static const Color darkForegroundColor = MapOverlayStyle.darkForeground;

  /// Subtle dark banner hairline border color.
  static const Color darkBorderColor = MapOverlayStyle.darkBorder;

  /// Status or error message announced to assistive technologies.
  final String message;

  /// Callback invoked when the user dismisses the banner.
  final VoidCallback onDismiss;

  /// Creates a [MapStatusBanner].
  const MapStatusBanner({
    super.key,
    required this.message,
    required this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    final isIOS = defaultTargetPlatform == TargetPlatform.iOS;
    final isDark = MapOverlayStyle.isDark(context);

    final surfaceColor = isDark ? darkSurfaceColor : lightSurfaceColor;
    final foregroundColor = isDark ? darkForegroundColor : lightForegroundColor;
    final borderColor = isDark ? darkBorderColor : lightBorderColor;
    final focusColor = MapOverlayStyle.accentColor(isDark: isDark);

    final baseStyle = isIOS
        ? CupertinoTheme.of(context).textTheme.textStyle.copyWith(fontSize: 14)
        : (Theme.of(context).textTheme.bodyMedium ??
              const TextStyle(fontSize: 14));
    final textStyle = baseStyle.copyWith(
      color: foregroundColor,
      fontWeight: FontWeight.w500,
    );

    final dismissIcon = ExcludeSemantics(
      child: Icon(
        isIOS ? CupertinoIcons.xmark : Icons.close_rounded,
        color: foregroundColor,
        size: 18,
      ),
    );

    final dismissButton = MergeSemantics(
      child: Semantics(
        button: true,
        label: 'Dismiss status message',
        child: isIOS
            ? CupertinoButton(
                minimumSize: const Size(44, 44),
                padding: EdgeInsets.zero,
                borderRadius: BorderRadius.circular(22),
                focusColor: focusColor,
                onPressed: onDismiss,
                child: dismissIcon,
              )
            : Tooltip(
                message: 'Dismiss status message',
                excludeFromSemantics: true,
                child: InkWell(
                  borderRadius: BorderRadius.circular(24),
                  focusColor: focusColor.withValues(alpha: 0.36),
                  onTap: onDismiss,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      minWidth: 48,
                      minHeight: 48,
                    ),
                    child: Center(
                      widthFactor: 1.0,
                      heightFactor: 1.0,
                      child: dismissIcon,
                    ),
                  ),
                ),
              ),
      ),
    );

    final content = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(width: 14),
        Flexible(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Semantics(
              container: true,
              liveRegion: true,
              child: Text(message, style: textStyle),
            ),
          ),
        ),
        const SizedBox(width: 4),
        dismissButton,
      ],
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Semantics(
        container: true,
        explicitChildNodes: true,
        child: isIOS
            ? DecoratedBox(
                decoration: BoxDecoration(
                  color: surfaceColor,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: borderColor, width: 1.0),
                  boxShadow: MapOverlayStyle.ambientShadow(isDark: isDark),
                ),
                child: content,
              )
            : Material(
                color: surfaceColor,
                elevation: 2.0,
                shadowColor: MapOverlayStyle.materialShadowColor(
                  isDark: isDark,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: BorderSide(color: borderColor, width: 1.0),
                ),
                clipBehavior: Clip.antiAlias,
                child: content,
              ),
      ),
    );
  }
}
