import 'dart:math' as math;

import 'package:bikespotnyc/features/map/widgets/map_overlay_style.dart';
// ignore: deprecated_member_use
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

/// Platform-adaptive floating action button to recenter the map on the user.
class AdaptiveFab extends StatelessWidget {
  /// Soft translucent light surface color for the recenter control.
  static const Color lightSurfaceColor = MapOverlayStyle.lightSurface;

  /// Subtle light hairline border color.
  static const Color lightBorderColor = MapOverlayStyle.lightBorder;

  /// Soft translucent dark surface color for the recenter control.
  static const Color darkSurfaceColor = MapOverlayStyle.darkSurface;

  /// Subtle dark hairline border color.
  static const Color darkBorderColor = MapOverlayStyle.darkBorder;

  /// Callback invoked when the user taps the recenter button.
  final VoidCallback onPressed;

  /// Optional semantic sort key for screen-reader traversal ordering.
  final SemanticsSortKey? sortKey;

  /// Optional keyboard focus order for [OrderedTraversalPolicy].
  final FocusOrder? focusOrder;

  /// When `true`, renders inline (without a root [Positioned]) for composition
  /// inside a parent layout such as a right-hand controls [Column].
  final bool inline;

  /// Creates an [AdaptiveFab].
  const AdaptiveFab({
    super.key,
    required this.onPressed,
    this.sortKey,
    this.focusOrder,
    this.inline = false,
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
    final isDark = MapOverlayStyle.isDark(context);
    final surfaceColor = isDark ? darkSurfaceColor : lightSurfaceColor;
    final borderColor = isDark ? darkBorderColor : lightBorderColor;
    final iconColor = MapOverlayStyle.accentColor(isDark: isDark);

    if (defaultTargetPlatform == TargetPlatform.iOS) {
      final padding = MediaQuery.paddingOf(context);
      final control = _wrapTraversal(
        MergeSemantics(
          child: Semantics(
            button: true,
            label: 'Center map on my location',
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: surfaceColor,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: borderColor, width: 1.0),
                boxShadow: MapOverlayStyle.ambientShadow(isDark: isDark),
              ),
              child: CupertinoButton(
                minimumSize: const Size(44, 44),
                padding: const EdgeInsets.all(8.0),
                borderRadius: BorderRadius.circular(13),
                focusColor: iconColor,
                onPressed: onPressed,
                child: Icon(
                  CupertinoIcons.location_fill,
                  color: iconColor,
                  size: 20,
                ),
              ),
            ),
          ),
        ),
      );

      if (inline) {
        return control;
      }

      return Positioned(
        bottom: math.max(50.0, padding.bottom + 16.0),
        right: 15.0 + padding.right,
        child: control,
      );
    }

    return _wrapTraversal(
      SizedBox.square(
        dimension: 48.0,
        child: FloatingActionButton(
          tooltip: 'Center map on my location',
          backgroundColor: surfaceColor,
          foregroundColor: iconColor,
          elevation: 2.0,
          highlightElevation: 3.0,
          focusColor: iconColor.withValues(alpha: 0.36),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: borderColor, width: 1.0),
          ),
          onPressed: onPressed,
          child: const Icon(Icons.my_location_rounded, size: 22),
        ),
      ),
    );
  }
}
