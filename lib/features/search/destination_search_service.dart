import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:bikespotnyc/core/data/spots_repository.dart';
import 'package:bikespotnyc/features/search/shared_destination_parser.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// Destination search result ready for map camera fly-to and pin rendering.
class DestinationResult {
  /// Short primary place name or street address.
  final String title;

  /// Secondary neighborhood / borough / city subtitle.
  final String subtitle;

  /// Destination latitude in decimal degrees.
  final double latitude;

  /// Destination longitude in decimal degrees.
  final double longitude;

  /// Origin of this result (`'mapbox'` | `'offline_local'` | `'coordinates'`).
  final String resultType;

  /// Creates a [DestinationResult].
  const DestinationResult({
    required this.title,
    required this.subtitle,
    required this.latitude,
    required this.longitude,
    required this.resultType,
  });

  /// Serializes this destination to JSON for recent-search history.
  Map<String, dynamic> toJson() => <String, dynamic>{
    'title': title,
    'subtitle': subtitle,
    'latitude': latitude,
    'longitude': longitude,
    'result_type': resultType,
  };

  /// Parses a [DestinationResult] from JSON, returning `null` if invalid.
  static DestinationResult? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final title = raw['title']?.toString().trim() ?? '';
    final subtitle = raw['subtitle']?.toString().trim() ?? '';
    final lat = (raw['latitude'] as num?)?.toDouble();
    final lng = (raw['longitude'] as num?)?.toDouble();
    if (title.isEmpty || lat == null || lng == null) return null;
    return DestinationResult(
      title: title,
      subtitle: subtitle,
      latitude: lat,
      longitude: lng,
      resultType: raw['result_type']?.toString() ?? 'mapbox',
    );
  }
}

/// Offline NYC search index entry derived from bundled `spots.geojson`.
class _LocalIndexEntry {
  final String title;
  final String subtitle;
  final String searchable;
  final double latitude;
  final double longitude;

  const _LocalIndexEntry({
    required this.title,
    required this.subtitle,
    required this.searchable,
    required this.latitude,
    required this.longitude,
  });
}

/// Hybrid NYC destination search backed by Mapbox Geocoding v5 online and an
/// isolate-indexed offline fallback derived from `assets/spots.geojson`, plus
/// recent destination history persisted in `SharedPreferences`.
class DestinationSearchService {
  /// `SharedPreferences` key storing recent destination searches (max 5).
  static const String recentsPrefsKey = 'recent_destinations_v1';

  /// Maximum number of recent destinations retained.
  static const int maxRecents = 5;

  /// NYC geographic bounding box (`minLng,minLat,maxLng,maxLat`).
  static const String nycBbox = '-74.2591,40.4774,-73.7002,40.9176';

  /// Default proximity bias (Midtown Manhattan) when GPS is unavailable.
  static const double defaultProximityLat = 40.7484;
  static const double defaultProximityLng = -73.9857;

  final SpotsRepository _spotsRepository;
  final String _mapboxAccessToken;
  final http.Client _httpClient;
  final Future<SharedPreferences> Function() _prefsProvider;
  final Duration _requestTimeout;

  List<_LocalIndexEntry>? _localIndex;
  Future<List<_LocalIndexEntry>>? _localIndexFuture;

  /// Creates a [DestinationSearchService].
  DestinationSearchService({
    required SpotsRepository spotsRepository,
    String? mapboxAccessToken,
    http.Client? httpClient,
    Future<SharedPreferences> Function()? prefsProvider,
    Duration requestTimeout = const Duration(seconds: 5),
  }) : _spotsRepository = spotsRepository,
       _mapboxAccessToken =
           mapboxAccessToken ??
           const String.fromEnvironment('MAPBOX_ACCESS_TOKEN'),
       _httpClient = httpClient ?? http.Client(),
       _prefsProvider = prefsProvider ?? SharedPreferences.getInstance,
       _requestTimeout = requestTimeout;

  /// Searches destinations for [rawQuery], resolving direct coordinates and
  /// shared map links immediately, then querying Mapbox Geocoding v5 with
  /// offline fallback to the local NYC racks GeoJSON index.
  Future<List<DestinationResult>> search(
    String rawQuery, {
    double? proximityLat,
    double? proximityLng,
  }) async {
    final trimmed = rawQuery.trim();
    if (trimmed.isEmpty) {
      return <DestinationResult>[];
    }

    final parsed = SharedDestinationParser.parse(trimmed);
    if (parsed != null && parsed.hasCoordinates) {
      return <DestinationResult>[
        DestinationResult(
          title:
              parsed.label ??
              '${parsed.latitude!.toStringAsFixed(5)}, ${parsed.longitude!.toStringAsFixed(5)}',
          subtitle: 'Exact pin location',
          latitude: parsed.latitude!,
          longitude: parsed.longitude!,
          resultType: 'coordinates',
        ),
      ];
    }

    final effectiveQuery = (parsed?.query ?? trimmed).trim();
    if (effectiveQuery.isEmpty) {
      return <DestinationResult>[];
    }

    if (_mapboxAccessToken.trim().isNotEmpty) {
      final remote = await _searchMapbox(
        effectiveQuery,
        proximityLat: proximityLat ?? defaultProximityLat,
        proximityLng: proximityLng ?? defaultProximityLng,
      );
      if (remote.isNotEmpty) {
        return remote;
      }
    }

    return _searchLocalOffline(effectiveQuery);
  }

  /// Resolves a pasted or shared string directly into a list of matching
  /// [DestinationResult]s (preferring instant coordinates when available).
  Future<List<DestinationResult>> resolveSharedInput(
    String rawInput, {
    double? proximityLat,
    double? proximityLng,
  }) async {
    final parsed = SharedDestinationParser.parse(rawInput);
    if (parsed == null) return <DestinationResult>[];
    if (parsed.hasCoordinates) {
      return <DestinationResult>[
        DestinationResult(
          title:
              parsed.label ??
              '${parsed.latitude!.toStringAsFixed(5)}, ${parsed.longitude!.toStringAsFixed(5)}',
          subtitle: 'From shared link',
          latitude: parsed.latitude!,
          longitude: parsed.longitude!,
          resultType: 'coordinates',
        ),
      ];
    }
    final query = parsed.query;
    if (query == null || query.isEmpty) return <DestinationResult>[];
    return search(
      query,
      proximityLat: proximityLat,
      proximityLng: proximityLng,
    );
  }

  Future<List<DestinationResult>> _searchMapbox(
    String query, {
    required double proximityLat,
    required double proximityLng,
  }) async {
    final encodedQuery = Uri.encodeComponent(query);
    final uri = Uri.parse(
      'https://api.mapbox.com/geocoding/v5/mapbox.places/$encodedQuery.json'
      '?access_token=${Uri.encodeQueryComponent(_mapboxAccessToken)}'
      '&bbox=$nycBbox'
      '&proximity=$proximityLng,$proximityLat'
      '&types=poi,address,neighborhood,locality,place'
      '&autocomplete=true'
      '&limit=6',
    );
    try {
      final response = await _httpClient.get(uri).timeout(_requestTimeout);
      if (response.statusCode != 200) {
        return <DestinationResult>[];
      }
      final decoded = jsonDecode(response.body);
      if (decoded is! Map) return <DestinationResult>[];
      final rawFeatures = decoded['features'];
      if (rawFeatures is! List) return <DestinationResult>[];

      final results = <DestinationResult>[];
      for (final feature in rawFeatures) {
        if (feature is! Map) continue;
        final center = feature['center'];
        if (center is! List || center.length < 2) continue;
        final lng = (center[0] as num?)?.toDouble();
        final lat = (center[1] as num?)?.toDouble();
        if (lat == null || lng == null) continue;

        final text = feature['text']?.toString().trim() ?? '';
        final placeName = feature['place_name']?.toString().trim() ?? '';
        final title = text.isNotEmpty ? text : placeName;
        if (title.isEmpty) continue;

        var subtitle = '';
        if (placeName.startsWith(title) && placeName.length > title.length) {
          subtitle = placeName
              .substring(title.length)
              .replaceFirst(RegExp(r'^[,\s]+'), '')
              .trim();
        } else if (placeName != title) {
          subtitle = placeName;
        }

        results.add(
          DestinationResult(
            title: title,
            subtitle: subtitle,
            latitude: lat,
            longitude: lng,
            resultType: 'mapbox',
          ),
        );
      }
      return results;
    } catch (error) {
      debugPrint('Mapbox geocoding failed, falling back offline: $error');
      return <DestinationResult>[];
    }
  }

  Future<List<DestinationResult>> _searchLocalOffline(String query) async {
    try {
      final index = await _ensureLocalIndex();
      final needle = query.toLowerCase();
      final matches = <DestinationResult>[];
      for (final entry in index) {
        if (entry.searchable.contains(needle)) {
          matches.add(
            DestinationResult(
              title: entry.title,
              subtitle: entry.subtitle,
              latitude: entry.latitude,
              longitude: entry.longitude,
              resultType: 'offline_local',
            ),
          );
          if (matches.length >= 6) break;
        }
      }
      return matches;
    } catch (error) {
      debugPrint('Offline destination search failed: $error');
      return <DestinationResult>[];
    }
  }

  Future<List<_LocalIndexEntry>> _ensureLocalIndex() {
    final cached = _localIndex;
    if (cached != null) return Future<List<_LocalIndexEntry>>.value(cached);
    return _localIndexFuture ??= _buildLocalIndex().then((entries) {
      _localIndex = entries;
      return entries;
    });
  }

  Future<List<_LocalIndexEntry>> _buildLocalIndex() async {
    final uriString = await _spotsRepository.getInitialGeoJsonUri();
    final filePath = Uri.parse(uriString).toFilePath();
    return Isolate.run(() => _buildLocalIndexFromPath(filePath));
  }

  static List<_LocalIndexEntry> _buildLocalIndexFromPath(String filePath) {
    final file = File(filePath);
    if (!file.existsSync()) return const <_LocalIndexEntry>[];
    final decoded = jsonDecode(file.readAsStringSync());
    if (decoded is! Map) return const <_LocalIndexEntry>[];
    final rawFeatures = decoded['features'];
    if (rawFeatures is! List) return const <_LocalIndexEntry>[];

    final neighborhoods = <String, _LocalIndexEntry>{};
    final streets = <String, _LocalIndexEntry>{};
    final addresses = <_LocalIndexEntry>[];
    final seenAddresses = <String>{};

    for (final raw in rawFeatures) {
      if (raw is! Map) continue;
      final props = raw['properties'];
      final geom = raw['geometry'];
      if (props is! Map) continue;

      final coords = geom is Map ? geom['coordinates'] : null;
      final lng = (coords is List && coords.length >= 2)
          ? _parseNum(coords[0])
          : _parseNum(props['longitude']);
      final lat = (coords is List && coords.length >= 2)
          ? _parseNum(coords[1])
          : _parseNum(props['latitude']);
      if (lat == null || lng == null) continue;

      final borough =
          props['boroname']?.toString().trim() ??
          props['borough']?.toString().trim() ??
          'NYC';
      final nta = props['ntaname']?.toString().trim() ?? '';
      final onStreet = props['onstreet']?.toString().trim() ?? '';
      final ifoAddress = props['ifoaddress']?.toString().trim() ?? '';

      if (nta.isNotEmpty) {
        final key = nta.toLowerCase();
        neighborhoods.putIfAbsent(
          key,
          () => _LocalIndexEntry(
            title: nta,
            subtitle: '$borough · Offline neighborhood',
            searchable: '$key ${borough.toLowerCase()}',
            latitude: lat,
            longitude: lng,
          ),
        );
      }

      if (onStreet.isNotEmpty) {
        final key = '${onStreet.toLowerCase()}|${borough.toLowerCase()}';
        streets.putIfAbsent(
          key,
          () => _LocalIndexEntry(
            title: onStreet,
            subtitle: nta.isNotEmpty
                ? '$nta, $borough · Offline street'
                : '$borough · Offline street',
            searchable:
                '${onStreet.toLowerCase()} ${nta.toLowerCase()} ${borough.toLowerCase()}',
            latitude: lat,
            longitude: lng,
          ),
        );
      }

      if (ifoAddress.isNotEmpty && addresses.length < 2000) {
        final key = ifoAddress.toLowerCase();
        if (seenAddresses.add(key)) {
          addresses.add(
            _LocalIndexEntry(
              title: ifoAddress,
              subtitle: nta.isNotEmpty
                  ? '$nta, $borough · Offline rack address'
                  : '$borough · Offline rack address',
              searchable:
                  '$key ${nta.toLowerCase()} ${borough.toLowerCase()}',
              latitude: lat,
              longitude: lng,
            ),
          );
        }
      }
    }

    return <_LocalIndexEntry>[
      ...neighborhoods.values,
      ...streets.values,
      ...addresses,
    ];
  }

  static double? _parseNum(Object? raw) {
    if (raw is num) return raw.toDouble();
    if (raw == null) return null;
    return double.tryParse(raw.toString().trim());
  }

  /// Loads persisted recent destinations ordered most recent first.
  Future<List<DestinationResult>> getRecentDestinations() async {
    try {
      final prefs = await _prefsProvider();
      final raw = prefs.getString(recentsPrefsKey);
      if (raw == null || raw.trim().isEmpty) return <DestinationResult>[];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return <DestinationResult>[];
      final parsed = <DestinationResult>[];
      for (final item in decoded) {
        final result = DestinationResult.fromJson(item);
        if (result != null) {
          parsed.add(result);
        }
      }
      return parsed;
    } catch (_) {
      return <DestinationResult>[];
    }
  }

  /// Saves [destination] to the top of the recent history list (max 5).
  Future<void> addRecentDestination(DestinationResult destination) async {
    try {
      final existing = await getRecentDestinations();
      final updated = <DestinationResult>[
        destination,
        ...existing.where(
          (item) =>
              item.title.toLowerCase() != destination.title.toLowerCase() ||
              (item.latitude - destination.latitude).abs() > 0.0005,
        ),
      ];
      final capped = updated.take(maxRecents).toList(growable: false);
      final prefs = await _prefsProvider();
      await prefs.setString(
        recentsPrefsKey,
        jsonEncode(capped.map((e) => e.toJson()).toList(growable: false)),
      );
    } catch (error) {
      debugPrint('Failed to save recent destination: $error');
    }
  }

  /// Clears all saved recent destinations.
  Future<void> clearRecentDestinations() async {
    try {
      final prefs = await _prefsProvider();
      await prefs.remove(recentsPrefsKey);
    } catch (error) {
      debugPrint('Failed to clear recent destinations: $error');
    }
  }
}
