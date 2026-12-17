// ignore: deprecated_member_use
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// Shared, calm design tokens for floating map overlays, pins, and clusters.
class MapOverlayStyle {
  MapOverlayStyle._();

  /// Soft translucent light surface for floating controls and bottom sheets.
  static const Color lightSurface = Color(0xF2FFFFFF);

  /// Soft translucent dark slate surface for floating controls and sheets.
  static const Color darkSurface = Color(0xF01E293B);

  /// Primary light-mode ink color (`>= 12:1` on [lightSurface]).
  static const Color lightForeground = Color(0xFF1E293B);

  /// Primary dark-mode ink color (`>= 10:1` on [darkSurface]).
  static const Color darkForeground = Color(0xFFF1F5F9);

  /// Secondary light-mode text color (`>= 6.5:1` on [lightSurface]).
  static const Color lightSecondaryForeground = Color(0xFF475569);

  /// Secondary dark-mode text color (`>= 8.5:1` on [darkSurface]).
  static const Color darkSecondaryForeground = Color(0xFFCBD5E1);

  /// Subtle hairline border for light floating controls.
  static const Color lightBorder = Color(0xFFE2E8F0);

  /// Subtle hairline border for dark floating controls.
  static const Color darkBorder = Color(0xFF334155);

  /// Calm brand blue (`5.98:1` vs white) for racks, selected pills & actions.
  static const Color brandBlue = Color(0xFF1E63B5);

  /// Softened dark-mode blue accent (`>= 6.0:1` on [darkSurface]).
  static const Color darkAccentBlue = Color(0xFF60A5FA);

  /// Calm sage-emerald (`5.37:1` vs white) for Bike Corrals & corral pills.
  static const Color corralGreen = Color(0xFF13795B);

  /// Softened dark-mode emerald accent (`>= 7.5:1` on [darkSurface]).
  static const Color darkCorralGreen = Color(0xFF34D399);

  /// Soft coastal mint cluster fill (`< 100` spots).
  static const Color clusterSmallColor = Color(0xFFD3ECE6);

  /// Soft coastal teal cluster fill (`100 - 749` spots).
  static const Color clusterMediumColor = Color(0xFF9BD2CB);

  /// Soft coastal slate-blue cluster fill (`750+` spots).
  static const Color clusterLargeColor = Color(0xFF6FB3C8);

  /// Soft white halo stroke around map clusters and single pins.
  static const Color clusterHaloColor = Colors.white;

  /// Deep slate ink for cluster count labels (`>= 7.2:1` on all buckets).
  static const Color clusterCountTextColor = Color(0xFF0F172A);

  /// Resolves whether the ambient platform theme is dark.
  static bool isDark(BuildContext context) {
    final isIOS = defaultTargetPlatform == TargetPlatform.iOS;
    final brightness = isIOS
        ? (CupertinoTheme.maybeBrightnessOf(context) ??
              Theme.of(context).brightness)
        : Theme.of(context).brightness;
    return brightness == Brightness.dark;
  }

  /// Surface color for floating overlays in the active theme.
  static Color surfaceColor({required bool isDark}) =>
      isDark ? darkSurface : lightSurface;

  /// Primary text/icon color for floating overlays in the active theme.
  static Color foregroundColor({required bool isDark}) =>
      isDark ? darkForeground : lightForeground;

  /// Secondary muted text color in the active theme.
  static Color secondaryForegroundColor({required bool isDark}) =>
      isDark ? darkSecondaryForeground : lightSecondaryForeground;

  /// Hairline border color for floating overlays in the active theme.
  static Color borderColor({required bool isDark}) =>
      isDark ? darkBorder : lightBorder;

  /// Interactive accent/focus color in the active theme.
  static Color accentColor({required bool isDark}) =>
      isDark ? darkAccentBlue : brandBlue;

  /// Soft diffused ambient shadow for floating Cupertino surfaces.
  static List<BoxShadow> ambientShadow({required bool isDark}) => <BoxShadow>[
    BoxShadow(
      color: Color(isDark ? 0x3D000000 : 0x160F172A),
      blurRadius: 14,
      offset: const Offset(0, 4),
    ),
  ];

  /// Subtle Material shadow color matching [ambientShadow].
  static Color materialShadowColor({required bool isDark}) =>
      Color(isDark ? 0x55000000 : 0x260F172A);
}
