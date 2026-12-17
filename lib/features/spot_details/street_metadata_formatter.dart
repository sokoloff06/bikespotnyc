import 'package:bikespotnyc/core/models/parking_spot.dart';

/// Formats raw NYC Open Data bicycle rack metadata into clean, human-readable
/// street titles, cross-streets, neighborhood lines, and install years.
class StreetMetadataFormatter {
  StreetMetadataFormatter._();

  static const Set<String> _directionals = <String>{
    'N',
    'S',
    'E',
    'W',
    'NE',
    'NW',
    'SE',
    'SW',
  };

  static const Map<String, String> _suffixReplacements = <String, String>{
    'ST': 'St',
    'AV': 'Ave',
    'AVE': 'Ave',
    'BL': 'Blvd',
    'BLVD': 'Blvd',
    'PL': 'Pl',
    'RD': 'Rd',
    'DR': 'Dr',
    'PKWY': 'Pkwy',
    'LN': 'Ln',
    'CT': 'Ct',
    'TER': 'Ter',
    'SQ': 'Sq',
  };

  static const Map<String, String> _boroughNames = <String, String>{
    'MN': 'Manhattan',
    'BK': 'Brooklyn',
    'QN': 'Queens',
    'BX': 'Bronx',
    'SI': 'Staten Island',
  };

  static const Map<String, String> _cardinalSides = <String, String>{
    'N': 'North side',
    'S': 'South side',
    'E': 'East side',
    'W': 'West side',
    'NE': 'Northeast side',
    'NW': 'Northwest side',
    'SE': 'Southeast side',
    'SW': 'Southwest side',
  };

  static final RegExp _lowercaseCheck = RegExp(r'[a-z]');
  static final RegExp _ordinalSuffix = RegExp(r'^(\d+)(ST|ND|RD|TH)$');
  static final RegExp _leadingYear = RegExp(r'^(\d{4})');

  /// Normalizes spacing and legacy NYC DOT ALL-CAPS street strings (e.g.
  /// `"672 W 34 ST"` -> `"672 W 34 St"`) while preserving mixed-case text.
  static String normalizeStreetText(String raw) {
    final collapsed = raw.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (collapsed.isEmpty) {
      return '';
    }
    if (_lowercaseCheck.hasMatch(collapsed)) {
      return collapsed;
    }

    final words = collapsed.split(' ');
    final formatted = <String>[];
    for (final word in words) {
      formatted.add(_formatAllCapsWord(word));
    }
    return formatted.join(' ');
  }

  static String _formatAllCapsWord(String word) {
    if (word.contains('-')) {
      return word.split('-').map(_formatAllCapsToken).join('-');
    }
    return _formatAllCapsToken(word);
  }

  static String _formatAllCapsToken(String token) {
    if (token.isEmpty) {
      return token;
    }
    if (_directionals.contains(token)) {
      return token;
    }
    final suffix = _suffixReplacements[token];
    if (suffix != null) {
      return suffix;
    }
    final ordinalMatch = _ordinalSuffix.firstMatch(token);
    if (ordinalMatch != null) {
      return '${ordinalMatch.group(1)}${ordinalMatch.group(2)!.toLowerCase()}';
    }
    if (token.length == 1) {
      return token;
    }
    return token[0].toUpperCase() + token.substring(1).toLowerCase();
  }

  /// Resolves the full borough name from [ParkingSpot.boroughName] or the
  /// 2-letter [ParkingSpot.borough] code.
  static String displayBorough(ParkingSpot spot) {
    final full = spot.boroughName?.trim();
    if (full != null && full.isNotEmpty) {
      return normalizeStreetText(full);
    }
    final code = spot.borough.trim();
    if (code.isEmpty) {
      return '';
    }
    final mapped = _boroughNames[code.toUpperCase()];
    if (mapped != null) {
      return mapped;
    }
    return normalizeStreetText(code);
  }

  /// Returns the primary street-level title for a [spot], falling back cleanly
  /// through `ifoAddress` -> `onStreet` -> `siteId` -> rack type & borough.
  static String primaryTitle(ParkingSpot spot) {
    final ifo = spot.ifoAddress;
    if (ifo != null && ifo.isNotEmpty) {
      return normalizeStreetText(ifo);
    }
    final onStreet = spot.onStreet;
    if (onStreet != null && onStreet.isNotEmpty) {
      return normalizeStreetText(onStreet);
    }
    final siteId = spot.siteId.trim();
    if (siteId.isNotEmpty) {
      return siteId;
    }
    final borough = displayBorough(spot);
    if (borough.isNotEmpty) {
      return '${spot.rackType.displayName} · $borough';
    }
    return spot.rackType.displayName;
  }

  /// Returns a concise cross-street & side-of-street subtitle, or `null` when
  /// none of those properties are present.
  static String? crossStreetSubtitle(ParkingSpot spot) {
    final sideKey = spot.sideOfStreet?.trim().toUpperCase();
    final side = sideKey != null ? _cardinalSides[sideKey] : null;
    final from = spot.fromStreet != null
        ? normalizeStreetText(spot.fromStreet!)
        : null;
    final to = spot.toStreet != null
        ? normalizeStreetText(spot.toStreet!)
        : null;

    final hasFrom = from != null && from.isNotEmpty;
    final hasTo = to != null && to.isNotEmpty;

    if (hasFrom && hasTo) {
      return side != null ? '$side · $from – $to' : 'Between $from & $to';
    }
    if (hasFrom || hasTo) {
      final single = hasFrom ? from : to!;
      return side != null ? '$side · Near $single' : 'Near $single';
    }
    return side;
  }

  /// Combines [ParkingSpot.neighborhood] and [displayBorough] cleanly.
  static String neighborhoodLine(ParkingSpot spot) {
    final rawNeighborhood = spot.neighborhood;
    final neighborhood = rawNeighborhood != null && rawNeighborhood.isNotEmpty
        ? normalizeStreetText(rawNeighborhood)
        : '';
    final borough = displayBorough(spot);

    if (neighborhood.isNotEmpty && borough.isNotEmpty) {
      if (neighborhood.toLowerCase() == borough.toLowerCase()) {
        return borough;
      }
      return '$neighborhood, $borough';
    }
    return neighborhood.isNotEmpty ? neighborhood : borough;
  }

  /// Extracts a valid 4-digit install year, omitting the NYC DOT `"1900/01/01"`
  /// unknown-date sentinel.
  static String? installYear(ParkingSpot spot) {
    final raw = spot.dateInstalled?.trim();
    if (raw == null || raw.isEmpty) {
      return null;
    }
    final match = _leadingYear.firstMatch(raw);
    if (match == null) {
      return null;
    }
    final year = int.tryParse(match.group(1)!);
    if (year == null || year <= 1900) {
      return null;
    }
    return year.toString();
  }

  /// Whether [ParkingSpot.siteId] adds information beyond [primaryTitle].
  static bool showsSecondarySiteId(ParkingSpot spot) {
    final siteId = spot.siteId.trim();
    return siteId.isNotEmpty && primaryTitle(spot) != siteId;
  }
}
