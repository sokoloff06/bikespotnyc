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

  /// Neutral slate (`7.57:1` vs white) for the selected `All` mixed-mode pill.
  static const Color allSlate = Color(0xFF475569);

  /// Calm brand blue (`5.98:1` vs white) for racks, selected pills & actions.
  static const Color brandBlue = Color(0xFF1E63B5);

  /// Softened dark-mode blue accent (`>= 6.0:1` on [darkSurface]).
  static const Color darkAccentBlue = Color(0xFF60A5FA);

  /// Calm sage-emerald (`5.37:1` vs white) for Bike Corrals & corral pills.
  static const Color corralGreen = Color(0xFF13795B);

  /// Softened dark-mode emerald accent (`>= 7.5:1` on [darkSurface]).
  static const Color darkCorralGreen = Color(0xFF34D399);

  /// High-contrast violet (`7.11:1` vs white) for Sheltered street parking.
  static const Color secureViolet = Color(0xFF6D28D9);

  /// Softened dark-mode violet accent (`>= 5.4:1` on [darkSurface]).
  static const Color darkSecureViolet = Color(0xFFA78BFA);

  /// Warm copper (`7.31:1` vs white) for Local Law 51 indoor parking garages.
  static const Color garageCopper = Color(0xFF9A3412);

  /// Softened dark-mode copper accent (`>= 6.4:1` on [darkSurface]).
  static const Color darkGarageCopper = Color(0xFFFB923C);

  /// Enclosed pod pin fill (`7.11:1` vs white halo).
  static const Color securePodColor = Color(0xFF6D28D9);

  /// Covered shelter pin fill (`5.70:1` vs white halo).
  static const Color secureShelterColor = Color(0xFF7C3AED);

  /// Staffed indoor garage pin fill (`7.31:1` vs white halo).
  static const Color secureGarageColor = Color(0xFF9A3412);

  /// Soft lavender cluster fill (`< 5` sheltered spots).
  static const Color secureClusterSmallColor = Color(0xFFEDE9FE);

  /// Medium lavender cluster fill (`5 - 14` sheltered spots).
  static const Color secureClusterMediumColor = Color(0xFFDDD6FE);

  /// Larger violet-mist cluster fill (`15+` sheltered spots).
  static const Color secureClusterLargeColor = Color(0xFFC4B5FD);

  /// Deep indigo ink for sheltered cluster counts (`>= 9.4:1` on all buckets).
  static const Color secureClusterCountTextColor = Color(0xFF1E1B4B);

  /// Soft warm peach cluster fill (`< 20` garages).
  static const Color garageClusterSmallColor = Color(0xFFFFEDD5);

  /// Medium warm amber-peach cluster fill (`20 - 99` garages).
  static const Color garageClusterMediumColor = Color(0xFFFED7AA);

  /// Larger warm copper-tint cluster fill (`100+` garages).
  static const Color garageClusterLargeColor = Color(0xFFFDBA74);

  /// Deep espresso ink for garage cluster counts (`>= 9.7:1` on all buckets).
  static const Color garageClusterCountTextColor = Color(0xFF431407);

  /// Soft emerald-mint cluster fill (`< 20` Bike Corrals).
  static const Color corralClusterSmallColor = Color(0xFFD1FAE5);

  /// Medium emerald-mint cluster fill (`20 - 99` Bike Corrals).
  static const Color corralClusterMediumColor = Color(0xFFA7F3D0);

  /// Larger emerald cluster fill (`100+` Bike Corrals).
  static const Color corralClusterLargeColor = Color(0xFF6EE7B7);

  /// Deep forest ink for Bike Corral cluster counts (`>= 6.3:1` on all buckets).
  static const Color corralClusterCountTextColor = Color(0xFF064E3B);

  /// Soft sky-blue cluster fill (`< 100` Sidewalk Racks).
  static const Color rackClusterSmallColor = Color(0xFFDBEAFE);

  /// Medium sky-blue cluster fill (`100 - 749` Sidewalk Racks).
  static const Color rackClusterMediumColor = Color(0xFFBFDBFE);

  /// Larger cornflower-blue cluster fill (`750+` Sidewalk Racks).
  static const Color rackClusterLargeColor = Color(0xFF93C5FD);

  /// Deep slate ink for Sidewalk Rack cluster counts (`>= 9.8:1` on all buckets).
  static const Color rackClusterCountTextColor = Color(0xFF0F172A);

  /// Neutral slate cluster fill (`< 100` spots in mixed `All` mode).
  static const Color clusterSmallColor = Color(0xFFE2E8F0);

  /// Neutral slate cluster fill (`100 - 749` spots in mixed `All` mode).
  static const Color clusterMediumColor = Color(0xFFCBD5E1);

  /// Neutral slate cluster fill (`750+` spots in mixed `All` mode).
  static const Color clusterLargeColor = Color(0xFF94A3B8);

  /// Soft white halo stroke around map clusters and single pins.
  static const Color clusterHaloColor = Colors.white;

  /// Deep slate ink for mixed `All` cluster count labels (`>= 6.9:1` on all buckets).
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
