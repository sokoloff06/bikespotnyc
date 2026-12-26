import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:bikespotnyc/core/data/spots_repository.dart';
import 'package:bikespotnyc/core/models/secure_spot.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show ByteData, rootBundle;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// [RemoteSpotsDataSource] backed by Firebase Storage `/files/secure_parking.geojson`.
class FirebaseStorageSecureSpotsDataSource implements RemoteSpotsDataSource {
  /// Creates a [FirebaseStorageSecureSpotsDataSource].
  FirebaseStorageSecureSpotsDataSource({FirebaseStorage? storage})
    : _storage = storage;

  final FirebaseStorage? _storage;

  Reference get _reference => (_storage ?? FirebaseStorage.instance)
      .ref('/files')
      .child('secure_parking.geojson');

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

/// Offline-first repository for NYC secure & covered bike parking GeoJSON data.
///
/// Cold starts seed `secure_parking.geojson` from bundled
/// `assets/secure_spots.geojson` with zero network calls, while
/// [syncRemoteSpotsInBackground] refreshes the cache atomically from Firebase
/// Storage `/files/secure_parking.geojson`.
class SecureSpotsRepository {
  static const String _assetKey = 'assets/secure_spots.geojson';
  static const String _geoJsonFileName = 'secure_parking.geojson';
  static const String _seedTempFileName = 'secure_parking.geojson.seed.tmp';
  static const String _downloadTempFileName =
      'secure_parking.geojson.download.tmp';
  static const String _shelteredFileName = 'secure_parking_sheltered.geojson';
  static const String _filterTempSuffix = '.filter.tmp';
  static const String _lastUpdatedKey = 'secure_parking_last_updated_timestamp';
  static const Set<String> _shelteredTierWireValues = <String>{
    'enclosed_pod',
    'covered_shelter',
  };

  /// Creates a [SecureSpotsRepository] with optional dependency hooks for testing.
  SecureSpotsRepository({
    Future<Directory> Function()? supportDirProvider,
    Future<ByteData> Function(String key)? assetLoader,
    Future<SharedPreferences> Function()? prefsProvider,
    RemoteSpotsDataSource? remoteDataSource,
    Future<void> Function(
      String sourcePath,
      String tempPath,
      SecurityTier tier,
    )?
    filterFileWriter,
  }) : _supportDirProvider =
           supportDirProvider ?? getApplicationSupportDirectory,
       _assetLoader = assetLoader ?? rootBundle.load,
       _prefsProvider = prefsProvider ?? SharedPreferences.getInstance,
       _remoteDataSource =
           remoteDataSource ?? FirebaseStorageSecureSpotsDataSource(),
       _filterFileWriter = filterFileWriter ?? _defaultFilterFileWriter;

  final Future<Directory> Function() _supportDirProvider;
  final Future<ByteData> Function(String key) _assetLoader;
  final Future<SharedPreferences> Function() _prefsProvider;
  final RemoteSpotsDataSource _remoteDataSource;
  final Future<void> Function(
    String sourcePath,
    String tempPath,
    SecurityTier tier,
  )
  _filterFileWriter;

  final StreamController<String> _updatedController =
      StreamController<String>.broadcast();
  final Map<String, Future<String>> _inFlightDerivations =
      <String, Future<String>>{};
  Map<String, SecureSpot>? _spotIndex;
  int _indexedGeneration = -1;
  Future<String>? _inFlightSeed;
  Future<bool>? _inFlightSync;
  int _datasetGeneration = 0;
  bool _disposed = false;

  /// Broadcast stream emitting the updated local GeoJSON URI after remote syncs.
  Stream<String> get onSecureSpotsUpdated => _updatedController.stream;

  /// Returns a ready-to-render local `file://` URI without waiting on network.
  Future<String> getInitialGeoJsonUri() {
    final activeSeed = _inFlightSeed;
    if (activeSeed != null) {
      return activeSeed;
    }
    final completer = Completer<String>();
    _inFlightSeed = completer.future;
    _doGetInitialGeoJsonUri().then(
      (uri) {
        if (identical(_inFlightSeed, completer.future)) {
          _inFlightSeed = null;
        }
        completer.complete(uri);
      },
      onError: (Object error, StackTrace stackTrace) {
        if (identical(_inFlightSeed, completer.future)) {
          _inFlightSeed = null;
        }
        completer.completeError(error, stackTrace);
      },
    );
    return completer.future;
  }

  Future<String> _doGetInitialGeoJsonUri() async {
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
      _invalidateSpotIndex();
      await _invalidateTierCaches(supportDir);
      return target.uri.toString();
    } catch (_) {
      await _deleteIfExists(seedTemp);
      rethrow;
    }
  }

  /// Returns a ready-to-render local `file://` URI filtered by [tier].
  ///
  /// Passing `null` returns the full secure & covered parking GeoJSON file.
  Future<String> getGeoJsonUriForTier(SecurityTier? tier) {
    if (tier == null) {
      return getInitialGeoJsonUri();
    }
    return _getOrDeriveFilteredGeoJsonUri(
      cacheKey: tier.wireValue,
      fileName: _tierFileName(tier),
      allowedTierWireValues: <String>{tier.wireValue},
      legacyTierHook: tier,
    );
  }

  /// Returns a ready-to-render local `file://` URI for sheltered street parking
  /// (enclosed pods and covered DOT shelters, excluding commercial garages).
  ///
  /// When [subTier] is provided, delegates directly to [getGeoJsonUriForTier].
  Future<String> getGeoJsonUriForSheltered({SecurityTier? subTier}) {
    if (subTier != null) {
      return getGeoJsonUriForTier(subTier);
    }
    return _getOrDeriveFilteredGeoJsonUri(
      cacheKey: 'sheltered',
      fileName: _shelteredFileName,
      allowedTierWireValues: _shelteredTierWireValues,
    );
  }

  Future<String> _getOrDeriveFilteredGeoJsonUri({
    required String cacheKey,
    required String fileName,
    required Set<String> allowedTierWireValues,
    SecurityTier? legacyTierHook,
  }) {
    final inFlight = _inFlightDerivations[cacheKey];
    if (inFlight != null) {
      return inFlight;
    }

    final completer = Completer<String>();
    _inFlightDerivations[cacheKey] = completer.future;
    _resolveFilteredGeoJsonUri(
      fileName: fileName,
      allowedTierWireValues: allowedTierWireValues,
      legacyTierHook: legacyTierHook,
    ).then(
      (uri) {
        if (identical(_inFlightDerivations[cacheKey], completer.future)) {
          _inFlightDerivations.remove(cacheKey);
        }
        completer.complete(uri);
      },
      onError: (Object error, StackTrace stackTrace) {
        if (identical(_inFlightDerivations[cacheKey], completer.future)) {
          _inFlightDerivations.remove(cacheKey);
        }
        completer.completeError(error, stackTrace);
      },
    );
    return completer.future;
  }

  Future<String> _resolveFilteredGeoJsonUri({
    required String fileName,
    required Set<String> allowedTierWireValues,
    SecurityTier? legacyTierHook,
  }) async {
    final supportDir = await _supportDirProvider();
    final targetFile = File('${supportDir.path}/$fileName');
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
        if (legacyTierHook != null &&
            !identical(_filterFileWriter, _defaultFilterFileWriter)) {
          await _filterFileWriter(sourceFile.path, tempFile.path, legacyTierHook);
        } else {
          final allowedList = allowedTierWireValues.toList(growable: false);
          await Isolate.run(
            () => _writeFilteredGeoJsonSync(
              sourceFile.path,
              tempFile.path,
              allowedList,
            ),
          );
        }
        if (_datasetGeneration != generation) {
          await _deleteIfExists(tempFile);
          continue;
        }
        if (!await tempFile.exists() || await tempFile.length() == 0) {
          throw const FileSystemException(
            'Filtered secure GeoJSON temp file was missing or empty',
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

  static String _tierFileName(SecurityTier tier) =>
      'secure_parking_${tier.wireValue}.geojson';

  static Future<void> _defaultFilterFileWriter(
    String sourcePath,
    String tempPath,
    SecurityTier tier,
  ) {
    final allowedList = <String>[tier.wireValue];
    return Isolate.run(
      () => _writeFilteredGeoJsonSync(sourcePath, tempPath, allowedList),
    );
  }

  static void _writeFilteredGeoJsonSync(
    String sourcePath,
    String tempPath,
    List<String> allowedTierWireValues,
  ) {
    final allowedSet = allowedTierWireValues.toSet();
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

    final filtered = <dynamic>[
      for (final feature in rawFeatures)
        if (feature is Map<Object?, Object?> &&
            feature['properties'] is Map<Object?, Object?> &&
            allowedSet.contains(
              (feature['properties'] as Map<Object?, Object?>)['security_tier']
                  ?.toString()
                  .trim()
                  .toLowerCase(),
            ))
          feature,
    ];

    final output = Map<String, dynamic>.from(decoded);
    output['features'] = filtered;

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

  Future<void> _invalidateTierCaches(Directory supportDir) async {
    await _deleteIfExists(File('${supportDir.path}/$_shelteredFileName'));
    for (final tier in SecurityTier.values) {
      await _deleteIfExists(File('${supportDir.path}/${_tierFileName(tier)}'));
    }
  }

  void _invalidateSpotIndex() {
    _spotIndex = null;
    _indexedGeneration = -1;
  }

  /// Looks up a [SecureSpot] by [secureId] using a lazily built in-memory index.
  Future<SecureSpot?> findById(String secureId) async {
    final trimmed = secureId.trim();
    if (trimmed.isEmpty) return null;

    if (_spotIndex == null || _indexedGeneration != _datasetGeneration) {
      final generation = _datasetGeneration;
      final uri = await getInitialGeoJsonUri();
      final file = File.fromUri(Uri.parse(uri));
      final raw = await file.readAsString();
      final decoded = jsonDecode(raw);
      final map = <String, SecureSpot>{};
      if (decoded is Map<String, dynamic>) {
        final features = decoded['features'];
        if (features is List) {
          for (final item in features) {
            if (item is! Map) continue;
            final rawProps = item['properties'];
            if (rawProps is! Map) continue;
            final rawGeom = item['geometry'];
            final spot = SecureSpot.fromJson(
              Map<String, dynamic>.from(rawProps),
              geometry: rawGeom is Map ? Map<String?, Object?>.from(rawGeom) : null,
            );
            if (spot.secureId.isNotEmpty) {
              map[spot.secureId] = spot;
            }
          }
        }
      }
      if (_datasetGeneration == generation || _spotIndex == null) {
        _spotIndex = map;
        _indexedGeneration = _datasetGeneration;
      }
      return map[trimmed];
    }

    return _spotIndex?[trimmed];
  }

  /// Checks Firebase Storage for a newer secure parking dataset and updates atomically.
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
        debugPrint('Unexpected secure parking sync error: $error');
        completer.complete(false);
      },
    );
    return completer.future;
  }

  Future<bool> _performBackgroundSync() async {
    File? downloadTemp;
    try {
      final prefs = await _prefsProvider();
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
      _invalidateSpotIndex();
      await _invalidateTierCaches(supportDir);

      if (remoteUpdated != null) {
        await prefs.setString(_lastUpdatedKey, remoteUpdated.toIso8601String());
      }

      if (!_disposed && !_updatedController.isClosed) {
        _updatedController.add(target.uri.toString());
      }
      return true;
    } catch (error) {
      if (downloadTemp != null) {
        await _deleteIfExists(downloadTemp);
      }
      debugPrint('Error syncing secure parking spots from remote: $error');
      return false;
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
    _updatedController.close();
  }
}
