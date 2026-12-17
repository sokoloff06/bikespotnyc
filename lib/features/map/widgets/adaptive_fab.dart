import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

/// Platform-adaptive floating action button to recenter the map on the user.
class AdaptiveFab extends StatelessWidget {
  /// High-contrast light surface color for the iOS recenter control.
  static const Color lightSurfaceColor = Color(0xFFFFFFFF);

  /// High-contrast light border color (`>= 3:1` against [lightSurfaceColor]).
  static const Color lightBorderColor = Color(0xFF6B7280);

  /// High-contrast dark surface color for the iOS recenter control.
  static const Color darkSurfaceColor = Color(0xFF1C1C1E);

  /// High-contrast dark border color (`>= 3:1` against [darkSurfaceColor]).
  static const Color darkBorderColor = Color(0xFF9CA3AF);

  /// Callback invoked when the user taps the recenter button.
  final VoidCallback onPressed;

  /// Optional semantic sort key for screen-reader traversal ordering.
  final SemanticsSortKey? sortKey;

  /// Optional keyboard focus order for [OrderedTraversalPolicy].
  final FocusOrder? focusOrder;

  /// Creates an [AdaptiveFab].
  const AdaptiveFab({
    super.key,
    required this.onPressed,
    this.sortKey,
    this.focusOrder,
  });

  Widget _wrapTraversal(Widget child) {
    var wrapped = child;
    if (focusOrder != null) {
      wrapped = FocusTraversalOrder(order: focusOrder!, child: wrapped);
    }
    if (sortKey != null) {
      wrapped = Semantics(
        sortKey: sortKey,
        explicitChildNodes: true,
        child: wrapped,
      );
    }
    return wrapped;
  }

  @override
  Widget build(BuildContext context) {
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      final isDark =
          (CupertinoTheme.maybeBrightnessOf(context) ??
              Theme.of(context).brightness) ==
          Brightness.dark;
      final surfaceColor = isDark ? darkSurfaceColor : lightSurfaceColor;
      final borderColor = isDark ? darkBorderColor : lightBorderColor;
      final iconColor = isDark
          ? const Color(0xFF66B2FF)
          : const Color(0xFF0056B3);
      final padding = MediaQuery.paddingOf(context);

      return Positioned(
        bottom: math.max(50.0, padding.bottom + 16.0),
        right: 15.0 + padding.right,
        child: _wrapTraversal(
          MergeSemantics(
            child: Semantics(
              button: true,
              label: 'Center map on my location',
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: surfaceColor,
                  shape: BoxShape.circle,
                  border: Border.all(color: borderColor, width: 1.0),
                  boxShadow: [
                    BoxShadow(
                      color: CupertinoColors.black.withValues(alpha: 0.15),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: CupertinoButton(
                  minimumSize: const Size(44, 44),
                  padding: const EdgeInsets.all(8.0),
                  borderRadius: BorderRadius.circular(50),
                  focusColor: iconColor,
                  onPressed: onPressed,
                  child: Icon(CupertinoIcons.location_fill, color: iconColor),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return _wrapTraversal(
      FloatingActionButton(
        tooltip: 'Center map on my location',
        focusColor: const Color(0xFF0056B3).withValues(alpha: 0.24),
        onPressed: onPressed,
        child: const Icon(Icons.my_location),
      ),
    );
  }
}
