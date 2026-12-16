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
      return Positioned(
        bottom: 50,
        right: 15,
        child: MergeSemantics(
          child: Semantics(
            button: true,
            label: 'Center map on my location',
            child: CupertinoButton(
              minimumSize: const Size(44, 44),
              color: CupertinoColors.white.withValues(alpha: 0.8),
              padding: const EdgeInsets.all(8.0),
              borderRadius: BorderRadius.circular(50),
              onPressed: onPressed,
              child: const Icon(
                CupertinoIcons.location_fill,
                color: CupertinoColors.activeBlue,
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
