// ignore: deprecated_member_use
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// Platform-adaptive single-pointer zoom controls (`+` / `-`) for WCAG 2.5.1.
class MapZoomControls extends StatelessWidget {
  /// High-contrast light surface color.
  static const Color lightSurfaceColor = Color(0xFFFFFFFF);

  /// High-contrast light foreground/icon color (`>= 4.5:1` on [lightSurfaceColor]).
  static const Color lightForegroundColor = Color(0xFF111827);

  /// High-contrast light border color (`>= 3:1` on [lightSurfaceColor]).
  static const Color lightBorderColor = Color(0xFF6B7280);

  /// High-contrast light keyboard focus outline/tint color.
  static const Color lightFocusColor = Color(0xFF0056B3);

  /// High-contrast dark surface color.
  static const Color darkSurfaceColor = Color(0xFF1C1C1E);

  /// High-contrast dark foreground/icon color (`>= 4.5:1` on [darkSurfaceColor]).
  static const Color darkForegroundColor = Color(0xFFF9FAFB);

  /// High-contrast dark border color (`>= 3:1` on [darkSurfaceColor]).
  static const Color darkBorderColor = Color(0xFF9CA3AF);

  /// High-contrast dark keyboard focus outline/tint color.
  static const Color darkFocusColor = Color(0xFF66B2FF);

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
    final brightness = isIOS
        ? (CupertinoTheme.maybeBrightnessOf(context) ??
              Theme.of(context).brightness)
        : Theme.of(context).brightness;
    final isDark = brightness == Brightness.dark;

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
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: borderColor, width: 1.0),
          boxShadow: [
            BoxShadow(
              color: CupertinoColors.black.withValues(alpha: 0.16),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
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
                top: Radius.circular(11),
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
                bottom: Radius.circular(11),
              ),
              onPressed: onZoomOut,
            ),
          ],
        ),
      );
    }

    return Material(
      color: surfaceColor,
      elevation: 3.0,
      shadowColor: Colors.black.withValues(alpha: 0.25),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: borderColor, width: 1.0),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _ZoomIconButton(
            label: 'Zoom in',
            icon: Icons.add,
            isIOS: false,
            foregroundColor: foregroundColor,
            focusColor: focusColor.withValues(alpha: 0.24),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(11)),
            onPressed: onZoomIn,
          ),
          divider,
          _ZoomIconButton(
            label: 'Zoom out',
            icon: Icons.remove,
            isIOS: false,
            foregroundColor: foregroundColor,
            focusColor: focusColor.withValues(alpha: 0.24),
            borderRadius: const BorderRadius.vertical(
              bottom: Radius.circular(11),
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
      child: Icon(icon, color: foregroundColor, size: 22),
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
