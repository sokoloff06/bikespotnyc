// ignore: deprecated_member_use
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// Platform-adaptive floating action button to recenter the map on the user.
class AdaptiveFab extends StatelessWidget {
  /// Callback invoked when the user taps the recenter button.
  final VoidCallback onPressed;

  /// Creates an [AdaptiveFab].
  const AdaptiveFab({super.key, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      final surfaceColor = CupertinoColors.systemBackground.resolveFrom(
        context,
      );
      final borderColor = CupertinoColors.separator.resolveFrom(context);
      final iconColor = const CupertinoDynamicColor.withBrightness(
        color: Color(0xFF0056B3),
        darkColor: Color(0xFF66B2FF),
      ).resolveFrom(context);

      return Positioned(
        bottom: 50,
        right: 15,
        child: MergeSemantics(
          child: Semantics(
            button: true,
            label: 'Center map on my location',
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: surfaceColor,
                shape: BoxShape.circle,
                border: Border.all(color: borderColor),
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
                onPressed: onPressed,
                child: Icon(
                  CupertinoIcons.location_fill,
                  color: iconColor,
                ),
              ),
            ),
          ),
        ),
      );
    }

    return FloatingActionButton(
      tooltip: 'Center map on my location',
      onPressed: onPressed,
      child: const Icon(Icons.my_location),
    );
  }
}
