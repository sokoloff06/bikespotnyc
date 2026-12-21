import 'dart:async';
import 'dart:convert';

import 'package:bikespotnyc/core/models/parking_spot.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Immutable record of a user-bookmarked NYC bicycle parking spot.
class SavedSpotEntry {
  /// Bookmarked parking spot metadata and coordinates.
  final ParkingSpot spot;

  /// UTC timestamp when the user saved this spot.
  final DateTime savedAt;

  /// Optional short personal note (e.g. `"Near side door"`).
  final String? note;

  /// Creates a [SavedSpotEntry].
  const SavedSpotEntry({
    required this.spot,
    required this.savedAt,
    this.note,
  });

  /// Serializes this entry to JSON.
  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'spot': spot.toJson(),
      'saved_at': savedAt.toUtc().toIso8601String(),
      if (note != null && note!.trim().isNotEmpty) 'note': note!.trim(),
    };
  }

  /// Parses a [SavedSpotEntry] from JSON, returning `null` if invalid.
  static SavedSpotEntry? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final rawSpot = raw['spot'];
    if (rawSpot is! Map) return null;
    final spot = ParkingSpot.fromJson(Map<String, dynamic>.from(rawSpot));
    if (spot.siteId.isEmpty) return null;
    final rawSavedAt = raw['saved_at']?.toString();
    final savedAt =
        (rawSavedAt != null ? DateTime.tryParse(rawSavedAt) : null)?.toUtc() ??
        DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
    final rawNote = raw['note']?.toString().trim();
    return SavedSpotEntry(
      spot: spot,
      savedAt: savedAt,
      note: (rawNote == null || rawNote.isEmpty) ? null : rawNote,
    );
  }
}

/// Offline-first local repository for bookmarked bicycle parking spots backed
/// by `SharedPreferences` with serialized write queuing.
class SavedSpotsRepository extends ChangeNotifier {
  /// `SharedPreferences` key storing the JSON array of saved spot entries.
  static const String prefsKey = 'saved_parking_spots_v1';

  final Future<SharedPreferences> Function() _prefsProvider;
  final DateTime Function() _clock;
  final List<SavedSpotEntry> _entries = <SavedSpotEntry>[];
  Future<void>? _loadFuture;
  Future<void>? _writeQueue;
  bool _loaded = false;
  bool _disposed = false;

  /// Creates a [SavedSpotsRepository].
  SavedSpotsRepository({
    Future<SharedPreferences> Function()? prefsProvider,
    DateTime Function()? clock,
  }) : _prefsProvider = prefsProvider ?? SharedPreferences.getInstance,
       _clock = clock ?? DateTime.now;

  /// Whether initial disk load has finished.
  bool get isLoaded => _loaded;

  /// Number of currently saved parking spots.
  int get count => _entries.length;

  /// Read-only list of saved entries ordered most-recently-saved first.
  List<SavedSpotEntry> get entries =>
      List<SavedSpotEntry>.unmodifiable(_entries);

  /// Returns whether [siteId] is currently bookmarked.
  bool isSaved(String siteId) {
    if (siteId.isEmpty) return false;
    return _entries.any((entry) => entry.spot.siteId == siteId);
  }

  /// Loads persisted saved spots once. Safe to call repeatedly.
  Future<void> load() {
    return _loadFuture ??= _doLoad();
  }

  Future<void> _doLoad() async {
    try {
      final prefs = await _prefsProvider();
      final raw = prefs.getString(prefsKey);
      if (raw != null && raw.trim().isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          final parsed = <SavedSpotEntry>[];
          final seenIds = <String>{};
          for (final item in decoded) {
            final entry = SavedSpotEntry.fromJson(item);
            if (entry != null && seenIds.add(entry.spot.siteId)) {
              parsed.add(entry);
            }
          }
          parsed.sort((a, b) => b.savedAt.compareTo(a.savedAt));
          _entries
            ..clear()
            ..addAll(parsed);
        }
      }
    } catch (error) {
      debugPrint('Failed to load saved parking spots: $error');
    } finally {
      _loaded = true;
      _safeNotifyListeners();
    }
  }

  /// Toggles bookmark state for [spot]. Returns the new `isSaved` state.
  Future<bool> toggleSpot(ParkingSpot spot, {String? note}) {
    return _enqueue<bool>(() async {
      await load();
      final index = _entries.indexWhere((e) => e.spot.siteId == spot.siteId);
      final bool nowSaved;
      if (index >= 0) {
        _entries.removeAt(index);
        nowSaved = false;
      } else {
        _entries.insert(
          0,
          SavedSpotEntry(
            spot: spot,
            savedAt: _clock().toUtc(),
            note: note,
          ),
        );
        nowSaved = true;
      }
      await _persistCurrentEntries();
      _safeNotifyListeners();
      return nowSaved;
    });
  }

  /// Removes the saved spot with [siteId] if present.
  Future<void> removeSpot(String siteId) {
    return _enqueue<void>(() async {
      await load();
      final before = _entries.length;
      _entries.removeWhere((e) => e.spot.siteId == siteId);
      if (_entries.length != before) {
        await _persistCurrentEntries();
        _safeNotifyListeners();
      }
    });
  }

  /// Encodes current saved spots into a GeoJSON `FeatureCollection` string
  /// suitable for a Mapbox highlight ring layer.
  String toGeoJsonString() {
    final features = <Map<String, dynamic>>[
      for (final entry in _entries)
        <String, dynamic>{
          'type': 'Feature',
          'geometry': <String, dynamic>{
            'type': 'Point',
            'coordinates': <double>[
              entry.spot.longitude,
              entry.spot.latitude,
            ],
          },
          'properties': <String, dynamic>{
            'site_id': entry.spot.siteId,
          },
        },
    ];
    return jsonEncode(<String, dynamic>{
      'type': 'FeatureCollection',
      'features': features,
    });
  }

  Future<void> _persistCurrentEntries() async {
    try {
      final prefs = await _prefsProvider();
      final payload = jsonEncode(
        _entries.map((entry) => entry.toJson()).toList(growable: false),
      );
      await prefs.setString(prefsKey, payload);
    } catch (error) {
      debugPrint('Failed to persist saved parking spots: $error');
    }
  }

  Future<T> _enqueue<T>(Future<T> Function() action) {
    final previous = _writeQueue;
    final completer = Completer<T>();

    Future<void> run() async {
      try {
        completer.complete(await action());
      } catch (error, stackTrace) {
        completer.completeError(error, stackTrace);
      }
    }

    late final Future<void> current;
    current = (previous == null ? run() : previous.whenComplete(run))
        .whenComplete(() {
          if (identical(_writeQueue, current)) {
            _writeQueue = null;
          }
        });
    _writeQueue = current;
    return completer.future;
  }

  void _safeNotifyListeners() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
