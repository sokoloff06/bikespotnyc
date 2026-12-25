/// Map filter modes for NYC bicycle parking spots.
enum SpotFilter {
  /// Shows regular NYC bike parking (corrals and sidewalk racks) plus
  /// sheltered street parking (enclosed pods and DOT shelters).
  all(wireValue: 'all', label: 'All', semanticsLabel: 'All bike parking spots'),

  /// Shows sheltered street bike parking (enclosed pods and DOT shelters).
  shelteredOnly(
    wireValue: 'sheltered',
    label: 'Sheltered',
    semanticsLabel: 'Sheltered bike parking only',
  ),

  /// Shows NYC Local Law 51 staffed indoor parking garages only.
  garagesOnly(
    wireValue: 'garages',
    label: 'Garages',
    semanticsLabel: 'Indoor parking garages only',
  ),

  /// Shows only NYC DOT in-street Bike Corrals.
  corralsOnly(
    wireValue: 'corrals',
    label: 'Bike Corrals',
    semanticsLabel: 'Bike Corrals only',
  ),

  /// Shows only sidewalk bicycle racks, excluding Bike Corrals.
  sidewalkRacksOnly(
    wireValue: 'racks',
    label: 'Sidewalk Racks',
    semanticsLabel: 'Sidewalk Racks only',
  );

  /// Creates a [SpotFilter] variant.
  const SpotFilter({
    required this.wireValue,
    required this.label,
    required this.semanticsLabel,
  });

  /// Analytics wire identifier logged on filter switches.
  final String wireValue;

  /// Visible pill label displayed in the map filter bar.
  final String label;

  /// Screen-reader announcement label for this filter option.
  final String semanticsLabel;

  /// Whether the regular racks/corrals GeoJSON layer group should be visible.
  bool get showsRegularLayer =>
      this == SpotFilter.all ||
      this == SpotFilter.corralsOnly ||
      this == SpotFilter.sidewalkRacksOnly;

  /// Whether the secure/sheltered GeoJSON layer group should be visible.
  bool get showsSecureLayer =>
      this == SpotFilter.all ||
      this == SpotFilter.shelteredOnly ||
      this == SpotFilter.garagesOnly;

  /// Whether secondary `All Sheltered` / `Pods` / `Shelters` pills are shown.
  bool get showsShelteredSubcategories => this == SpotFilter.shelteredOnly;

  /// Whether this filter hides regular racks/corrals and shows only secure data.
  bool get isSecureOnlyOverlay =>
      this == SpotFilter.shelteredOnly || this == SpotFilter.garagesOnly;

  /// Returns whether GeoJSON [properties] identify a NYC DOT Bike Corral.
  static bool isBikeCorralProperties(Map<Object?, Object?>? properties) {
    if (properties == null) return false;
    final program = properties['program']?.toString().trim();
    if (program == 'Bike Corral') {
      return true;
    }
    final rackType = properties['racktype']?.toString().toUpperCase() ?? '';
    return rackType.contains('CORRAL');
  }

  /// Returns whether a GeoJSON [feature] object identifies a Bike Corral.
  static bool isBikeCorralFeature(Map<Object?, Object?>? feature) {
    if (feature == null) return false;
    final rawProperties = feature['properties'];
    if (rawProperties is! Map<Object?, Object?>) return false;
    return isBikeCorralProperties(rawProperties);
  }

  /// Returns whether GeoJSON [properties] satisfy this filter.
  bool matchesProperties(Map<Object?, Object?>? properties) {
    switch (this) {
      case SpotFilter.all:
        return true;
      case SpotFilter.shelteredOnly:
      case SpotFilter.garagesOnly:
        return false;
      case SpotFilter.corralsOnly:
        return isBikeCorralProperties(properties);
      case SpotFilter.sidewalkRacksOnly:
        return !isBikeCorralProperties(properties);
    }
  }

  /// Returns whether a GeoJSON [feature] object satisfies this filter.
  bool matchesFeature(Map<Object?, Object?>? feature) {
    switch (this) {
      case SpotFilter.all:
        return true;
      case SpotFilter.shelteredOnly:
      case SpotFilter.garagesOnly:
        return false;
      case SpotFilter.corralsOnly:
        return isBikeCorralFeature(feature);
      case SpotFilter.sidewalkRacksOnly:
        return !isBikeCorralFeature(feature);
    }
  }
}
