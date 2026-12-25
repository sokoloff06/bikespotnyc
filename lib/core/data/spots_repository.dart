import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:bikespotnyc/core/models/spot_filter.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show ByteData, rootBundle;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

/// Remote storage abstraction for checking and downloading bike spot GeoJSON.
abstract interface class RemoteSpotsDataSource {
  /// Returns the remote GeoJSON updated timestamp, or `null` if unavailable.
  Future<DateTime?> getRemoteUpdatedTimestamp();

  /// Downloads the remote GeoJSON file into [destination].
  Future<void> downloadToFile(File destination);
}

/// [RemoteSpotsDataSource] backed by Firebase Storage `/files/bike_spots.geojson`.
class FirebaseStorageSpotsDataSource implements RemoteSpotsDataSource {
  /// Creates a [FirebaseStorageSpotsDataSource].
  ///
  /// When [storage] is omitted, [FirebaseStorage.instance] is resolved lazily.
  FirebaseStorageSpotsDataSource({FirebaseStorage? storage})
    : _storage = storage;

  final FirebaseStorage? _storage;

  Reference get _reference => (_storage ?? FirebaseStorage.instance)
      .ref('/files')
      .child('bike_spots.geojson');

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

/// Offline-first repository for NYC bike parking GeoJSON data.
///
/// Cold starts seed `bike_spots.geojson` immediately from bundled assets with
/// zero network calls, while [syncRemoteSpotsInBackground] refreshes the local
/// cache atomically and notifies listeners via [onSpotsUpdated].
class SpotsRepository {
  static const String _assetKey = 'assets/spots.geojson';
  static const String _geoJsonFileName = 'bike_spots.geojson';
  static const String _corralsFileName = 'bike_spots_corrals.geojson';
  static const String _racksFileName = 'bike_spots_racks.geojson';
  static const String _seedTempFileName = 'bike_spots.geojson.seed.tmp';
  static const String _downloadTempFileName = 'bike_spots.geojson.download.tmp';
  static const String _filterTempSuffix = '.filter.tmp';
  static const String _legacyDbFileName = 'parking_spots.db';
  static const String _lastUpdatedKey = 'last_updated_timestamp';

  /// Creates a [SpotsRepository] with optional dependency hooks for testing.
  SpotsRepository({
    Future<Directory> Function()? supportDirProvider,
    Future<Directory> Function()? documentsDirProvider,
    Future<ByteData> Function(String key)? assetLoader,
    Future<SharedPreferences> Function()? prefsProvider,
    RemoteSpotsDataSource? remoteDataSource,
    Future<void> Function(String path)? databaseDeleter,
    Future<void> Function(
      String sourcePath,
      String tempPath,
      SpotFilter filter,
    )?
    filterFileWriter,
  }) : _supportDirProvider =
           supportDirProvider ?? getApplicationSupportDirectory,
       _documentsDirProvider =
           documentsDirProvider ?? getApplicationDocumentsDirectory,
       _assetLoader = assetLoader ?? rootBundle.load,
       _prefsProvider = prefsProvider ?? SharedPreferences.getInstance,
       _remoteDataSource = remoteDataSource ?? FirebaseStorageSpotsDataSource(),
       _databaseDeleter = databaseDeleter ?? deleteDatabase,
       _filterFileWriter = filterFileWriter ?? _defaultFilterFileWriter;

  final Future<Directory> Function() _supportDirProvider;
  final Future<Directory> Function() _documentsDirProvider;
  final Future<ByteData> Function(String key) _assetLoader;
  final Future<SharedPreferences> Function() _prefsProvider;
  final RemoteSpotsDataSource _remoteDataSource;
  final Future<void> Function(String path) _databaseDeleter;
  final Future<void> Function(
    String sourcePath,
    String tempPath,
    SpotFilter filter,
  )
  _filterFileWriter;

  final StreamController<String> _spotsUpdatedController =
      StreamController<String>.broadcast();
  final Map<SpotFilter, Future<String>> _inFlightFilterDerivations =
      <SpotFilter, Future<String>>{};
  Future<bool>? _inFlightSync;
  int _datasetGeneration = 0;
  bool _legacyCleanupCompleted = false;
  bool _disposed = false;

  /// Broadcast stream emitting the updated local GeoJSON URI after syncs.
  Stream<String> get onSpotsUpdated => _spotsUpdatedController.stream;

  /// Returns a ready-to-render local `file://` URI without waiting on network.
  ///
  /// If a non-empty cached `bike_spots.geojson` exists, its URI is returned
  /// immediately. Otherwise, the bundled asset is atomically seeded first.
  Future<String> getInitialGeoJsonUri() async {
    final supportDir = await _supportDirProvider();
    final target = File('${supportDir.path}/$_geoJsonFileName');
    if (await target.exists() && await target.length() > 0) {
      return target.uri.toString();
    }

    await supportDir.create(recursive: true);
    final seedTemp = File('${supportDir.path}/$_seedTempFileName');
    try {
      final byteData = await _assetLoader(_assetKey);
      final bytes = byteData.buffer.asUint8List(
        byteData.offsetInBytes,
        byteData.lengthInBytes,
      );
      await seedTemp.writeAsBytes(bytes, flush: true);
      await seedTemp.rename(target.path);
      _datasetGeneration++;
      await _invalidateFilteredCaches(supportDir);
      return target.uri.toString();
    } catch (_) {
      await _deleteIfExists(seedTemp);
      rethrow;
    }
  }

  /// Returns a ready-to-render local `file://` URI for [filter].
  ///
  /// [SpotFilter.all] delegates directly to [getInitialGeoJsonUri]. Derived
  /// filtered GeoJSON files (`bike_spots_corrals.geojson` and
  /// `bike_spots_racks.geojson`) are cached on disk, rebuilt off the main
  /// isolate via [Isolate.run] on cache miss, written atomically via
  /// `.filter.tmp` rename, and deduplicated across concurrent calls.
  Future<String> getGeoJsonUriForFilter(SpotFilter filter) {
    if (filter == SpotFilter.all || filter.isSecureOnlyOverlay) {
      return getInitialGeoJsonUri();
    }
    final inFlight = _inFlightFilterDerivations[filter];
    if (inFlight != null) {
      return inFlight;
    }

    final completer = Completer<String>();
    _inFlightFilterDerivations[filter] = completer.future;
    _resolveFilteredGeoJsonUri(filter).then(
      (uri) {
        if (identical(_inFlightFilterDerivations[filter], completer.future)) {
          _inFlightFilterDerivations.remove(filter);
        }
        completer.complete(uri);
      },
      onError: (Object error, StackTrace stackTrace) {
        if (identical(_inFlightFilterDerivations[filter], completer.future)) {
          _inFlightFilterDerivations.remove(filter);
        }
        completer.completeError(error, stackTrace);
      },
    );
    return completer.future;
  }

  Future<String> _resolveFilteredGeoJsonUri(SpotFilter filter) async {
    final supportDir = await _supportDirProvider();
    final targetFile = File('${supportDir.path}/${_filteredFileName(filter)}');
    final tempFile = File('${targetFile.path}$_filterTempSuffix');

    while (true) {
      final generation = _datasetGeneration;
      if (await targetFile.exists() && await targetFile.length() > 0) {
        if (_datasetGeneration == generation) {
          return targetFile.uri.toString();
        }
        continue;
      }

      await supportDir.create(recursive: true);
      await _deleteIfExists(tempFile);
      await getInitialGeoJsonUri();
      final sourceFile = File('${supportDir.path}/$_geoJsonFileName');
      if (_datasetGeneration != generation) {
        continue;
      }

      try {
        await _filterFileWriter(sourceFile.path, tempFile.path, filter);
        if (_datasetGeneration != generation) {
          await _deleteIfExists(tempFile);
          continue;
        }
        if (!await tempFile.exists() || await tempFile.length() == 0) {
          throw const FileSystemException(
            'Filtered GeoJSON temp file was missing or empty',
          );
        }
        await tempFile.rename(targetFile.path);
        if (_datasetGeneration != generation) {
          await _deleteIfExists(targetFile);
          continue;
        }
        return targetFile.uri.toString();
      } catch (_) {
        await _deleteIfExists(tempFile);
        rethrow;
      }
    }
  }

  static String _filteredFileName(SpotFilter filter) {
    switch (filter) {
      case SpotFilter.all:
      case SpotFilter.shelteredOnly:
      case SpotFilter.garagesOnly:
        return _geoJsonFileName;
      case SpotFilter.corralsOnly:
        return _corralsFileName;
      case SpotFilter.sidewalkRacksOnly:
        return _racksFileName;
    }
  }

  static Future<void> _defaultFilterFileWriter(
    String sourcePath,
    String tempPath,
    SpotFilter filter,
  ) {
    return Isolate.run(
      () => _writeFilteredGeoJsonSync(sourcePath, tempPath, filter),
    );
  }

  static void _writeFilteredGeoJsonSync(
    String sourcePath,
    String tempPath,
    SpotFilter filter,
  ) {
    final raw = File(sourcePath).readAsStringSync();
    final decoded = jsonDecode(raw);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('GeoJSON root must be an object');
    }
    final rawFeatures = decoded['features'];
    if (rawFeatures is! List<dynamic>) {
      throw const FormatException(
        'GeoJSON FeatureCollection missing features list',
      );
    }

    final filteredFeatures = <dynamic>[
      for (final feature in rawFeatures)
        if (feature is Map<Object?, Object?> && filter.matchesFeature(feature))
          feature,
    ];

    final output = Map<String, dynamic>.from(decoded);
    output['features'] = filteredFeatures;

    final tempFile = File(tempPath);
    try {
      tempFile.writeAsStringSync(jsonEncode(output), flush: true);
    } catch (_) {
      if (tempFile.existsSync()) {
        tempFile.deleteSync();
      }
      rethrow;
    }
  }

  Future<void> _invalidateFilteredCaches(Directory supportDir) async {
    await _deleteIfExists(File('${supportDir.path}/$_corralsFileName'));
    await _deleteIfExists(File('${supportDir.path}/$_racksFileName'));
  }

  /// Checks Firebase Storage for a newer GeoJSON dataset and updates atomically.
  ///
  /// Concurrent calls share the active in-flight [Future]. Returns `true` when
  /// a new non-empty dataset was downloaded and applied, or `false` when the
  /// cache is already current, the repository is disposed, or sync fails.
  Future<bool> syncRemoteSpotsInBackground() {
    if (_disposed) {
      return Future<bool>.value(false);
    }
    final activeSync = _inFlightSync;
    if (activeSync != null) {
      return activeSync;
    }

    final completer = Completer<bool>();
    _inFlightSync = completer.future;
    _performBackgroundSync().then(
      (updated) {
        _inFlightSync = null;
        completer.complete(updated);
      },
      onError: (Object error, StackTrace stackTrace) {
        _inFlightSync = null;
        debugPrint('Unexpected background sync error: $error');
        completer.complete(false);
      },
    );
    return completer.future;
  }

  Future<bool> _performBackgroundSync() async {
    File? downloadTemp;
    try {
      final prefs = await _prefsProvider();
      if (!_legacyCleanupCompleted) {
        await _cleanupLegacyDatabase(prefs);
        _legacyCleanupCompleted = true;
      }

      final supportDir = await _supportDirProvider();
      final target = File('${supportDir.path}/$_geoJsonFileName');
      downloadTemp = File('${supportDir.path}/$_downloadTempFileName');

      final remoteUpdated = await _remoteDataSource.getRemoteUpdatedTimestamp();
      final savedTimestamp = prefs.getString(_lastUpdatedKey);

      if (remoteUpdated != null &&
          savedTimestamp == remoteUpdated.toIso8601String() &&
          await target.exists() &&
          await target.length() > 0) {
        return false;
      }

      await supportDir.create(recursive: true);
      await _deleteIfExists(downloadTemp);
      await _remoteDataSource.downloadToFile(downloadTemp);

      if (!await downloadTemp.exists() || await downloadTemp.length() == 0) {
        await _deleteIfExists(downloadTemp);
        return false;
      }

      await downloadTemp.rename(target.path);
      _datasetGeneration++;
      await _invalidateFilteredCaches(supportDir);

      if (remoteUpdated != null) {
        await prefs.setString(_lastUpdatedKey, remoteUpdated.toIso8601String());
      }

      if (!_disposed && !_spotsUpdatedController.isClosed) {
        _spotsUpdatedController.add(target.uri.toString());
      }
      return true;
    } catch (error) {
      if (downloadTemp != null) {
        await _deleteIfExists(downloadTemp);
      }
      debugPrint('Error syncing bike spots from remote: $error');
      return false;
    }
  }

  Future<void> _cleanupLegacyDatabase(SharedPreferences prefs) async {
    try {
      final docsDir = await _documentsDirProvider();
      final dbPath = '${docsDir.path}/$_legacyDbFileName';
      final dbFile = File(dbPath);
      if (await dbFile.exists()) {
        await _databaseDeleter(dbPath);
        await prefs.remove(_lastUpdatedKey);
      }
    } catch (error) {
      debugPrint('Error deleting legacy database: $error');
    }
  }

  Future<void> _deleteIfExists(File file) async {
    try {
      if (await file.exists()) {
        await file.delete();
      }
    } catch (error) {
      debugPrint('Error deleting temp file ${file.path}: $error');
    }
  }

  /// Releases stream resources held by this repository.
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _spotsUpdatedController.close();
  }
}
