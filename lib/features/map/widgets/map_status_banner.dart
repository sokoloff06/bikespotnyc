// ignore: deprecated_member_use
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// Accessible live-region banner for map location and filter status feedback.
class MapStatusBanner extends StatelessWidget {
  /// High-contrast light banner surface color.
  static const Color lightSurfaceColor = Color(0xFFFFFFFF);

  /// High-contrast light banner text and icon color.
  static const Color lightForegroundColor = Color(0xFF111827);

  /// High-contrast light banner border color.
  static const Color lightBorderColor = Color(0xFF6B7280);

  /// High-contrast dark banner surface color.
  static const Color darkSurfaceColor = Color(0xFF1C1C1E);

  /// High-contrast dark banner text and icon color.
  static const Color darkForegroundColor = Color(0xFFF9FAFB);

  /// High-contrast dark banner border color.
  static const Color darkBorderColor = Color(0xFF9CA3AF);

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
    final brightness = isIOS
        ? (CupertinoTheme.maybeBrightnessOf(context) ??
              Theme.of(context).brightness)
        : Theme.of(context).brightness;
    final isDark = brightness == Brightness.dark;

    final surfaceColor = isDark ? darkSurfaceColor : lightSurfaceColor;
    final foregroundColor = isDark ? darkForegroundColor : lightForegroundColor;
    final borderColor = isDark ? darkBorderColor : lightBorderColor;
    final focusColor = isDark
        ? const Color(0xFF66B2FF)
        : const Color(0xFF0056B3);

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
        isIOS ? CupertinoIcons.xmark : Icons.close,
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
                  focusColor: focusColor.withValues(alpha: 0.24),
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
            child: Text(message, style: textStyle),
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
        liveRegion: true,
        explicitChildNodes: true,
        child: isIOS
            ? DecoratedBox(
                decoration: BoxDecoration(
                  color: surfaceColor,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: borderColor, width: 1.0),
                  boxShadow: [
                    BoxShadow(
                      color: CupertinoColors.black.withValues(alpha: 0.16),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: content,
              )
            : Material(
                color: surfaceColor,
                elevation: 3.0,
                shadowColor: Colors.black.withValues(alpha: 0.25),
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
