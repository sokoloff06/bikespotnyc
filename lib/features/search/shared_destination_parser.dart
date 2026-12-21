/// Result of parsing text or a URL shared/pasted from another app.
class ParsedSharedDestination {
  /// Human-readable place name or address label when extracted.
  final String? label;

  /// Exact latitude when encoded inside a URL, `geo:` URI, or coordinate pair.
  final double? latitude;

  /// Exact longitude when encoded inside a URL, `geo:` URI, or coordinate pair.
  final double? longitude;

  /// Cleaned text query to pass into geocoding when exact coordinates are absent.
  final String? query;

  /// Creates a [ParsedSharedDestination].
  const ParsedSharedDestination({
    this.label,
    this.latitude,
    this.longitude,
    this.query,
  });

  /// Whether exact latitude/longitude coordinates were extracted.
  bool get hasCoordinates => latitude != null && longitude != null;
}

/// Parses Google Maps links, Apple Maps links, `geo:` URIs, `bikespotnyc://`
/// links, raw coordinates, and multi-line shared venue messages into clean
/// coordinates or geocoding queries.
class SharedDestinationParser {
  SharedDestinationParser._();

  static final RegExp _rawCoordRegex = RegExp(
    r'^\s*(-?\d{1,2}\.\d+)\s*,\s*(-?\d{1,3}\.\d+)\s*$',
  );
  static final RegExp _googleAtCoordRegex = RegExp(
    r'@(-?\d{1,2}\.\d+),(-?\d{1,3}\.\d+)',
  );
  static final RegExp _coordPairRegex = RegExp(
    r'(-?\d{1,2}\.\d+)\s*,\s*(-?\d{1,3}\.\d+)',
  );
  static final RegExp _googlePlaceNameRegex = RegExp(
    r'/maps/place/([^/@?#]+)',
  );
  static final RegExp _urlRegex = RegExp(r'https?://\S+', caseSensitive: false);
  static final RegExp _geoLabelRegex = RegExp(r'\(([^)]+)\)\s*$');

  /// Parses [raw] text or URI string from clipboard paste or OS Share Sheet.
  ///
  /// Returns `null` when [raw] is empty or contains no usable destination data.
  static ParsedSharedDestination? parse(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;

    // 1. Direct raw coordinate pair: "40.7429, -74.0041"
    final rawCoordMatch = _rawCoordRegex.firstMatch(trimmed);
    if (rawCoordMatch != null) {
      final lat = double.tryParse(rawCoordMatch.group(1)!);
      final lng = double.tryParse(rawCoordMatch.group(2)!);
      if (_isValidCoord(lat, lng)) {
        return ParsedSharedDestination(
          latitude: lat,
          longitude: lng,
          label: '${lat!.toStringAsFixed(5)}, ${lng!.toStringAsFixed(5)}',
        );
      }
    }

    // 2. geo: URI (geo:40.7429,-74.0041?q=40.7429,-74.0041(Label) or geo:0,0?q=Address)
    if (trimmed.toLowerCase().startsWith('geo:')) {
      return _parseGeoUri(trimmed);
    }

    // 3. bikespotnyc:// custom scheme
    if (trimmed.toLowerCase().startsWith('bikespotnyc://')) {
      return _parseCustomScheme(trimmed);
    }

    // 4. Embedded URL inside standalone or multi-line share text
    final urlMatch = _urlRegex.firstMatch(trimmed);
    if (urlMatch != null) {
      final urlString = urlMatch.group(0)!;
      final urlParsed = _parseHttpMapUrl(urlString);
      final textWithoutUrls = _cleanMultiLineShareText(trimmed);

      if (urlParsed != null && urlParsed.hasCoordinates) {
        return ParsedSharedDestination(
          latitude: urlParsed.latitude,
          longitude: urlParsed.longitude,
          label:
              urlParsed.label ??
              (textWithoutUrls.isNotEmpty ? textWithoutUrls : null),
          query: textWithoutUrls.isNotEmpty ? textWithoutUrls : urlParsed.query,
        );
      }

      if (textWithoutUrls.isNotEmpty) {
        return ParsedSharedDestination(
          label: textWithoutUrls,
          query: textWithoutUrls,
        );
      }

      if (urlParsed != null) {
        return urlParsed;
      }
    }

    // 5. Plain multi-line venue or address text
    final cleaned = _cleanMultiLineShareText(trimmed);
    if (cleaned.isEmpty) return null;
    return ParsedSharedDestination(label: cleaned, query: cleaned);
  }

  static ParsedSharedDestination? _parseGeoUri(String raw) {
    final uri = Uri.tryParse(raw);
    final body = raw.substring(4);
    final qIndex = body.indexOf('?');
    final coordPart = qIndex >= 0 ? body.substring(0, qIndex) : body;
    final baseCoord = _extractCoordPair(coordPart);
    final queryParam = uri?.queryParameters['q']?.trim();

    if (queryParam != null && queryParam.isNotEmpty) {
      final labelMatch = _geoLabelRegex.firstMatch(queryParam);
      final extractedLabel = labelMatch != null
          ? Uri.decodeComponent(labelMatch.group(1)!.replaceAll('+', ' ')).trim()
          : null;
      final strippedParam = labelMatch != null
          ? queryParam.substring(0, labelMatch.start).trim()
          : queryParam;
      final qCoord = _extractCoordPair(strippedParam);

      if (qCoord != null && (qCoord.$1 != 0.0 || qCoord.$2 != 0.0)) {
        return ParsedSharedDestination(
          latitude: qCoord.$1,
          longitude: qCoord.$2,
          label: (extractedLabel != null && extractedLabel.isNotEmpty)
              ? extractedLabel
              : '${qCoord.$1.toStringAsFixed(5)}, ${qCoord.$2.toStringAsFixed(5)}',
        );
      }
      if (baseCoord != null && (baseCoord.$1 != 0.0 || baseCoord.$2 != 0.0)) {
        return ParsedSharedDestination(
          latitude: baseCoord.$1,
          longitude: baseCoord.$2,
          label: strippedParam.isNotEmpty ? strippedParam : extractedLabel,
          query: strippedParam.isNotEmpty ? strippedParam : null,
        );
      }
      return ParsedSharedDestination(
        label: strippedParam,
        query: strippedParam,
      );
    }

    if (baseCoord != null && (baseCoord.$1 != 0.0 || baseCoord.$2 != 0.0)) {
      return ParsedSharedDestination(
        latitude: baseCoord.$1,
        longitude: baseCoord.$2,
        label:
            '${baseCoord.$1.toStringAsFixed(5)}, ${baseCoord.$2.toStringAsFixed(5)}',
      );
    }
    return null;
  }

  static ParsedSharedDestination? _parseCustomScheme(String raw) {
    final uri = Uri.tryParse(raw);
    if (uri == null) return null;
    final lat = double.tryParse(uri.queryParameters['lat'] ?? '');
    final lng = double.tryParse(uri.queryParameters['lng'] ?? '');
    final label =
        uri.queryParameters['label']?.trim() ??
        uri.queryParameters['q']?.trim();
    if (_isValidCoord(lat, lng)) {
      return ParsedSharedDestination(
        latitude: lat,
        longitude: lng,
        label: (label != null && label.isNotEmpty)
            ? label
            : '${lat!.toStringAsFixed(5)}, ${lng!.toStringAsFixed(5)}',
      );
    }
    if (label != null && label.isNotEmpty) {
      return ParsedSharedDestination(label: label, query: label);
    }
    return null;
  }

  static ParsedSharedDestination? _parseHttpMapUrl(String urlString) {
    final uri = Uri.tryParse(urlString);
    if (uri == null) return null;
    final host = uri.host.toLowerCase();

    // Google Maps /place/<Name>/@lat,lng
    final placeNameMatch = _googlePlaceNameRegex.firstMatch(uri.path);
    final placeLabel = placeNameMatch != null
        ? Uri.decodeComponent(placeNameMatch.group(1)!.replaceAll('+', ' '))
              .trim()
        : null;

    final queryLabel =
        uri.queryParameters['q']?.trim() ??
        uri.queryParameters['query']?.trim() ??
        uri.queryParameters['address']?.trim();

    final atMatch = _googleAtCoordRegex.firstMatch(urlString);
    if (atMatch != null) {
      final lat = double.tryParse(atMatch.group(1)!);
      final lng = double.tryParse(atMatch.group(2)!);
      if (_isValidCoord(lat, lng)) {
        return ParsedSharedDestination(
          latitude: lat,
          longitude: lng,
          label: _firstNonEmpty(<String?>[placeLabel, queryLabel]),
        );
      }
    }

    // Apple Maps & generic ll / coordinate / center / q=lat,lng params
    for (final paramKey in <String>['ll', 'coordinate', 'center', 'q', 'query']) {
      final rawParam = uri.queryParameters[paramKey];
      if (rawParam == null) continue;
      final coord = _extractCoordPair(rawParam);
      if (coord != null) {
        final labelCandidate = paramKey == 'q' || paramKey == 'query'
            ? placeLabel
            : _firstNonEmpty(<String?>[queryLabel, placeLabel]);
        return ParsedSharedDestination(
          latitude: coord.$1,
          longitude: coord.$2,
          label: labelCandidate,
        );
      }
    }

    // Shortlinks like maps.app.goo.gl carry no embedded coordinates/query
    if (host.contains('goo.gl') &&
        (queryLabel == null || queryLabel.isEmpty) &&
        (placeLabel == null || placeLabel.isEmpty)) {
      return null;
    }

    final fallbackText = _firstNonEmpty(<String?>[queryLabel, placeLabel]);
    if (fallbackText != null) {
      return ParsedSharedDestination(label: fallbackText, query: fallbackText);
    }
    return null;
  }

  static (double, double)? _extractCoordPair(String input) {
    final match = _coordPairRegex.firstMatch(input);
    if (match == null) return null;
    final lat = double.tryParse(match.group(1)!);
    final lng = double.tryParse(match.group(2)!);
    if (!_isValidCoord(lat, lng)) return null;
    return (lat!, lng!);
  }

  static bool _isValidCoord(double? lat, double? lng) {
    if (lat == null || lng == null) return false;
    return lat.isFinite &&
        lng.isFinite &&
        lat >= -90.0 &&
        lat <= 90.0 &&
        lng >= -180.0 &&
        lng <= 180.0;
  }

  static String _cleanMultiLineShareText(String raw) {
    final lines = raw
        .split(RegExp(r'[\r\n]+'))
        .map((line) => line.replaceAll(_urlRegex, '').trim())
        .where((line) => line.isNotEmpty)
        .toList(growable: false);
    if (lines.isEmpty) return '';
    return lines.join(', ');
  }

  static String? _firstNonEmpty(List<String?> candidates) {
    for (final c in candidates) {
      if (c != null && c.trim().isNotEmpty) {
        return c.trim();
      }
    }
    return null;
  }
}
