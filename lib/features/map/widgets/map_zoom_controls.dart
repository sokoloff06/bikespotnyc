import 'package:bikespotnyc/features/map/widgets/map_overlay_style.dart';
// ignore: deprecated_member_use
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// Platform-adaptive single-pointer zoom controls (`+` / `-`) for WCAG 2.5.1.
class MapZoomControls extends StatelessWidget {
  /// Soft translucent light surface color.
  static const Color lightSurfaceColor = MapOverlayStyle.lightSurface;

  /// Light foreground/icon color (`>= 4.5:1` on [lightSurfaceColor]).
  static const Color lightForegroundColor = MapOverlayStyle.lightForeground;

  /// Subtle light hairline border color.
  static const Color lightBorderColor = MapOverlayStyle.lightBorder;

  /// Light keyboard focus outline/tint color.
  static const Color lightFocusColor = MapOverlayStyle.brandBlue;

  /// Soft translucent dark surface color.
  static const Color darkSurfaceColor = MapOverlayStyle.darkSurface;

  /// Dark foreground/icon color (`>= 4.5:1` on [darkSurfaceColor]).
  static const Color darkForegroundColor = MapOverlayStyle.darkForeground;

  /// Subtle dark hairline border color.
  static const Color darkBorderColor = MapOverlayStyle.darkBorder;

  /// Dark keyboard focus outline/tint color.
  static const Color darkFocusColor = MapOverlayStyle.darkAccentBlue;

  /// Callback invoked when the user activates the Zoom in (`+`) control.
  final VoidCallback onZoomIn;

  /// Callback invoked when the user activates the Zoom out (`-`) control.
  final VoidCallback onZoomOut;

  /// Creates [MapZoomControls].
  const MapZoomControls({
    super.key,
    required this.onZoomIn,
    required this.onZoomOut,
  });

  @override
  Widget build(BuildContext context) {
    final isIOS = defaultTargetPlatform == TargetPlatform.iOS;
    final isDark = MapOverlayStyle.isDark(context);

    final surfaceColor = isDark ? darkSurfaceColor : lightSurfaceColor;
    final foregroundColor = isDark ? darkForegroundColor : lightForegroundColor;
    final borderColor = isDark ? darkBorderColor : lightBorderColor;
    final focusColor = isDark ? darkFocusColor : lightFocusColor;

    final divider = ColoredBox(
      color: borderColor,
      child: SizedBox(height: 1, width: isIOS ? 44 : 48),
    );

    if (isIOS) {
      return DecoratedBox(
        decoration: BoxDecoration(
          color: surfaceColor,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: borderColor, width: 1.0),
          boxShadow: MapOverlayStyle.ambientShadow(isDark: isDark),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _ZoomIconButton(
              label: 'Zoom in',
              icon: CupertinoIcons.plus,
              isIOS: true,
              foregroundColor: foregroundColor,
              focusColor: focusColor,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(13),
              ),
              onPressed: onZoomIn,
            ),
            divider,
            _ZoomIconButton(
              label: 'Zoom out',
              icon: CupertinoIcons.minus,
              isIOS: true,
              foregroundColor: foregroundColor,
              focusColor: focusColor,
              borderRadius: const BorderRadius.vertical(
                bottom: Radius.circular(13),
              ),
              onPressed: onZoomOut,
            ),
          ],
        ),
      );
    }

    return Material(
      color: surfaceColor,
      elevation: 2.0,
      shadowColor: MapOverlayStyle.materialShadowColor(isDark: isDark),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: borderColor, width: 1.0),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _ZoomIconButton(
            label: 'Zoom in',
            icon: Icons.add_rounded,
            isIOS: false,
            foregroundColor: foregroundColor,
            focusColor: focusColor.withValues(alpha: 0.36),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(13)),
            onPressed: onZoomIn,
          ),
          divider,
          _ZoomIconButton(
            label: 'Zoom out',
            icon: Icons.remove_rounded,
            isIOS: false,
            foregroundColor: foregroundColor,
            focusColor: focusColor.withValues(alpha: 0.36),
            borderRadius: const BorderRadius.vertical(
              bottom: Radius.circular(13),
            ),
            onPressed: onZoomOut,
          ),
        ],
      ),
    );
  }
}

class _ZoomIconButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool isIOS;
  final Color foregroundColor;
  final Color focusColor;
  final BorderRadius borderRadius;
  final VoidCallback onPressed;

  const _ZoomIconButton({
    required this.label,
    required this.icon,
    required this.isIOS,
    required this.foregroundColor,
    required this.focusColor,
    required this.borderRadius,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final iconWidget = ExcludeSemantics(
      child: Icon(icon, color: foregroundColor, size: 21),
    );

    final Widget button = isIOS
        ? CupertinoButton(
            minimumSize: const Size(44, 44),
            padding: EdgeInsets.zero,
            borderRadius: borderRadius,
            focusColor: focusColor,
            onPressed: onPressed,
            child: iconWidget,
          )
        : Tooltip(
            message: label,
            excludeFromSemantics: true,
            child: InkWell(
              borderRadius: borderRadius,
              focusColor: focusColor,
              onTap: onPressed,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                child: Center(
                  widthFactor: 1.0,
                  heightFactor: 1.0,
                  child: iconWidget,
                ),
              ),
            ),
          );

    return MergeSemantics(
      child: Semantics(button: true, label: label, child: button),
    );
  }
}
