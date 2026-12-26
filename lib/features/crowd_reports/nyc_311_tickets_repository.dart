import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:bikespotnyc/features/crowd_reports/models/spot_report_models.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Remote storage abstraction for `/files/nyc_311_tickets.json`.
abstract interface class RemoteNyc311TicketsDataSource {
  /// Returns the remote file updated timestamp, or `null` if unavailable.
  Future<DateTime?> getRemoteUpdatedTimestamp();

  /// Downloads `/files/nyc_311_tickets.json` into [destination].
  Future<void> downloadToFile(File destination);
}

/// Default [RemoteNyc311TicketsDataSource] backed by Firebase Storage.
class FirebaseStorageNyc311TicketsDataSource
    implements RemoteNyc311TicketsDataSource {
  /// Creates a [FirebaseStorageNyc311TicketsDataSource].
  FirebaseStorageNyc311TicketsDataSource({FirebaseStorage? storage})
    : _storage = storage;

  final FirebaseStorage? _storage;

  Reference get _reference => (_storage ?? FirebaseStorage.instance)
      .ref('/files')
      .child('nyc_311_tickets.json');

  @override
  Future<DateTime?> getRemoteUpdatedTimestamp() async {
    final metadata = await _reference.getMetadata();
    return metadata.updated;
  }

  @override
  Future<void> downloadToFile(File destination) async {
    await _reference.writeToFile(destination);
  }
}

/// Offline-first repository caching open NYC 311 DOT Bike Rack repair tickets.
class Nyc311TicketsRepository {
  static const String _cacheFileName = 'nyc_311_tickets.json';
  static const String _downloadTempFileName = 'nyc_311_tickets.download.tmp';
  static const String _lastUpdatedKey = 'nyc_311_tickets_last_updated';

  /// Creates an [Nyc311TicketsRepository].
  Nyc311TicketsRepository({
    Future<Directory> Function()? supportDirProvider,
    Future<SharedPreferences> Function()? prefsProvider,
    RemoteNyc311TicketsDataSource? remoteDataSource,
  }) : _supportDirProvider =
           supportDirProvider ?? getApplicationSupportDirectory,
       _prefsProvider = prefsProvider ?? SharedPreferences.getInstance,
       _remoteDataSource =
           remoteDataSource ?? FirebaseStorageNyc311TicketsDataSource();

  final Future<Directory> Function() _supportDirProvider;
  final Future<SharedPreferences> Function() _prefsProvider;
  final RemoteNyc311TicketsDataSource _remoteDataSource;

  List<Nyc311Ticket> _tickets = const <Nyc311Ticket>[];
  bool _loaded = false;
  Future<bool>? _inFlightSync;

  /// Currently loaded tickets in memory (empty until loaded or synced).
  List<Nyc311Ticket> get cachedTickets => _tickets;

  /// Loads cached tickets from local disk if present; never throws.
  Future<List<Nyc311Ticket>> loadCachedTickets() async {
    if (_loaded) return _tickets;
    try {
      final supportDir = await _supportDirProvider();
      final cacheFile = File('${supportDir.path}/$_cacheFileName');
      if (await cacheFile.exists() && await cacheFile.length() > 0) {
        final content = await cacheFile.readAsString();
        _tickets = parseTicketsJson(content);
      } else {
        _tickets = const <Nyc311Ticket>[];
      }
    } catch (error) {
      debugPrint('Failed to load cached NYC 311 tickets: $error');
      _tickets = const <Nyc311Ticket>[];
    } finally {
      _loaded = true;
    }
    return _tickets;
  }

  /// Checks Firebase Storage for a newer `/files/nyc_311_tickets.json` and
  /// atomically refreshes the local cache. Returns `true` when updated.
  Future<bool> syncInBackground() {
    final existing = _inFlightSync;
    if (existing != null) return existing;
    final future = _doSync().whenComplete(() {
      _inFlightSync = null;
    });
    _inFlightSync = future;
    return future;
  }

  Future<bool> _doSync() async {
    File? tempFile;
    try {
      final remoteUpdated = await _remoteDataSource.getRemoteUpdatedTimestamp();
      if (remoteUpdated == null) return false;

      final prefs = await _prefsProvider();
      final remoteIso = remoteUpdated.toUtc().toIso8601String();
      final localIso = prefs.getString(_lastUpdatedKey);

      final supportDir = await _supportDirProvider();
      final targetFile = File('${supportDir.path}/$_cacheFileName');
      if (localIso == remoteIso &&
          await targetFile.exists() &&
          await targetFile.length() > 0) {
        if (!_loaded) {
          await loadCachedTickets();
        }
        return false;
      }

      await supportDir.create(recursive: true);
      tempFile = File('${supportDir.path}/$_downloadTempFileName');
      await _remoteDataSource.downloadToFile(tempFile);
      final downloaded = await tempFile.readAsString();
      final parsed = parseTicketsJson(downloaded);
      await tempFile.rename(targetFile.path);
      tempFile = null;

      await prefs.setString(_lastUpdatedKey, remoteIso);
      _tickets = parsed;
      _loaded = true;
      return true;
    } catch (error) {
      debugPrint('NYC 311 tickets background sync skipped: $error');
      if (tempFile != null) {
        try {
          if (await tempFile.exists()) {
            await tempFile.delete();
          }
        } catch (_) {}
      }
      return false;
    }
  }

  /// Returns open NYC 311 DOT bike rack tickets within [radiusMeters] of
  /// (`lat`, `lng`), ordered closest-first.
  List<Nyc311Ticket> findNearbyTickets(
    double lat,
    double lng, {
    double radiusMeters = 35.0,
  }) {
    if (_tickets.isEmpty) return const <Nyc311Ticket>[];
    final matches = <(Nyc311Ticket, double)>[];
    for (final ticket in _tickets) {
      final dist = ticket.distanceMetersTo(lat, lng);
      if (dist <= radiusMeters) {
        matches.add((ticket, dist));
      }
    }
    matches.sort((a, b) => a.$2.compareTo(b.$2));
    return matches.map((entry) => entry.$1).toList(growable: false);
  }

  /// Safely parses a JSON payload produced by `nyc_311_etl.py`.
  @visibleForTesting
  static List<Nyc311Ticket> parseTicketsJson(String rawJson) {
    try {
      final decoded = jsonDecode(rawJson);
      final Object? rawList = decoded is Map<String, dynamic>
          ? decoded['tickets']
          : decoded;
      if (rawList is! List) return const <Nyc311Ticket>[];
      final parsed = <Nyc311Ticket>[];
      for (final item in rawList) {
        if (item is Map) {
          final ticket = Nyc311Ticket.fromJson(
            Map<String, dynamic>.from(item),
          );
          if (ticket != null) {
            parsed.add(ticket);
          }
        }
      }
      return List<Nyc311Ticket>.unmodifiable(parsed);
    } catch (_) {
      return const <Nyc311Ticket>[];
    }
  }
}
