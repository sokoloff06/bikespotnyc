import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:bikespotnyc/core/data/spots_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeRemoteSpotsDataSource implements RemoteSpotsDataSource {
  DateTime? remoteTimestamp;
  Future<void> Function(File destination)? onDownload;
  int metadataCallCount = 0;
  int downloadCallCount = 0;

  @override
  Future<DateTime?> getRemoteUpdatedTimestamp() async {
    metadataCallCount++;
    return remoteTimestamp;
  }

  @override
  Future<void> downloadToFile(File destination) async {
    downloadCallCount++;
    final handler = onDownload;
    if (handler != null) {
      await handler(destination);
      return;
    }
    await destination.writeAsString('{"type":"FeatureCollection","features":[]}');
  }
}

ByteData _utf8ByteData(String value) {
  final bytes = Uint8List.fromList(utf8.encode(value));
  return ByteData.sublistView(bytes);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempRoot;
  late Directory supportDir;
  late Directory docsDir;
  late _FakeRemoteSpotsDataSource remoteDataSource;
  late List<String> deletedDbPaths;

  setUp(() async {
    tempRoot = await Directory.systemTemp.createTemp('spots_repo_test_');
    supportDir = Directory('${tempRoot.path}/support')..createSync();
    docsDir = Directory('${tempRoot.path}/docs')..createSync();
    remoteDataSource = _FakeRemoteSpotsDataSource();
    deletedDbPaths = <String>[];
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  tearDown(() async {
    if (await tempRoot.exists()) {
      await tempRoot.delete(recursive: true);
    }
  });

  SpotsRepository createRepository({
    Future<ByteData> Function(String key)? assetLoader,
  }) {
    return SpotsRepository(
      supportDirProvider: () async => supportDir,
      documentsDirProvider: () async => docsDir,
      assetLoader: assetLoader ??
          (_) async => _utf8ByteData('{"type":"FeatureCollection","seed":true}'),
      prefsProvider: SharedPreferences.getInstance,
      remoteDataSource: remoteDataSource,
      databaseDeleter: (path) async {
        deletedDbPaths.add(path);
        final file = File(path);
        if (await file.exists()) {
          await file.delete();
        }
      },
    );
  }

  group('SpotsRepository initial offline loading', () {
    test('cold start seeds bike_spots.geojson from assets without network calls', () async {
      var assetLoadCount = 0;
      String? requestedAssetKey;
      final repo = createRepository(
        assetLoader: (key) async {
          assetLoadCount++;
          requestedAssetKey = key;
          return _utf8ByteData('{"type":"FeatureCollection","source":"asset"}');
        },
      );
      addTearDown(repo.dispose);

      final uri = await repo.getInitialGeoJsonUri();
      final targetFile = File('${supportDir.path}/bike_spots.geojson');
      final seedTempFile = File('${supportDir.path}/bike_spots.geojson.seed.tmp');

      expect(uri, targetFile.uri.toString());
      expect(requestedAssetKey, 'assets/spots.geojson');
      expect(assetLoadCount, 1);
      expect(remoteDataSource.metadataCallCount, 0);
      expect(remoteDataSource.downloadCallCount, 0);
      expect(await targetFile.exists(), isTrue);
      expect(
        await targetFile.readAsString(),
        '{"type":"FeatureCollection","source":"asset"}',
      );
      expect(await seedTempFile.exists(), isFalse);
    });

    test('warm start returns existing non-empty file immediately without asset or remote calls', () async {
      final targetFile = File('${supportDir.path}/bike_spots.geojson');
      await targetFile.writeAsString('{"type":"FeatureCollection","cached":true}');

      var assetLoadCount = 0;
      final repo = createRepository(
        assetLoader: (_) async {
          assetLoadCount++;
          return _utf8ByteData('should not be loaded');
        },
      );
      addTearDown(repo.dispose);

      final uri = await repo.getInitialGeoJsonUri();

      expect(uri, targetFile.uri.toString());
      expect(assetLoadCount, 0);
      expect(remoteDataSource.metadataCallCount, 0);
      expect(remoteDataSource.downloadCallCount, 0);
      expect(
        await targetFile.readAsString(),
        '{"type":"FeatureCollection","cached":true}',
      );
    });

    test('cold start re-seeds when existing bike_spots.geojson is empty', () async {
      final targetFile = File('${supportDir.path}/bike_spots.geojson');
      await targetFile.writeAsString('');

      var assetLoadCount = 0;
      final repo = createRepository(
        assetLoader: (_) async {
          assetLoadCount++;
          return _utf8ByteData('{"type":"FeatureCollection","reseeded":true}');
        },
      );
      addTearDown(repo.dispose);

      final uri = await repo.getInitialGeoJsonUri();

      expect(uri, targetFile.uri.toString());
      expect(assetLoadCount, 1);
      expect(
        await targetFile.readAsString(),
        '{"type":"FeatureCollection","reseeded":true}',
      );
    });
  });

  group('SpotsRepository background sync', () {
    test('skips download when remote timestamp matches saved timestamp and file is non-empty', () async {
      final timestamp = DateTime.utc(2026, 5, 1, 12, 0, 0);
      SharedPreferences.setMockInitialValues(<String, Object>{
        'last_updated_timestamp': timestamp.toIso8601String(),
      });
      final targetFile = File('${supportDir.path}/bike_spots.geojson');
      await targetFile.writeAsString('{"cached":true}');
      remoteDataSource.remoteTimestamp = timestamp;

      final repo = createRepository();
      addTearDown(repo.dispose);
      final emittedUris = <String>[];
      final sub = repo.onSpotsUpdated.listen(emittedUris.add);
      addTearDown(sub.cancel);

      final updated = await repo.syncRemoteSpotsInBackground();
      await pumpEventQueue();

      expect(updated, isFalse);
      expect(remoteDataSource.metadataCallCount, 1);
      expect(remoteDataSource.downloadCallCount, 0);
      expect(emittedUris, isEmpty);
    });

    test('downloads, atomically replaces, persists timestamp, and emits when remote is newer', () async {
      final oldTimestamp = DateTime.utc(2026, 5, 1, 12, 0, 0);
      final newTimestamp = DateTime.utc(2026, 5, 2, 12, 0, 0);
      SharedPreferences.setMockInitialValues(<String, Object>{
        'last_updated_timestamp': oldTimestamp.toIso8601String(),
      });
      final targetFile = File('${supportDir.path}/bike_spots.geojson');
      await targetFile.writeAsString('{"version":1}');

      remoteDataSource
        ..remoteTimestamp = newTimestamp
        ..onDownload = (dest) async {
          await dest.writeAsString('{"version":2}');
        };

      final repo = createRepository();
      addTearDown(repo.dispose);
      final emittedUris = <String>[];
      final sub = repo.onSpotsUpdated.listen(emittedUris.add);
      addTearDown(sub.cancel);

      final updated = await repo.syncRemoteSpotsInBackground();
      await pumpEventQueue();

      final downloadTemp = File('${supportDir.path}/bike_spots.geojson.download.tmp');
      final prefs = await SharedPreferences.getInstance();

      expect(updated, isTrue);
      expect(remoteDataSource.downloadCallCount, 1);
      expect(await targetFile.readAsString(), '{"version":2}');
      expect(await downloadTemp.exists(), isFalse);
      expect(prefs.getString('last_updated_timestamp'), newTimestamp.toIso8601String());
      expect(emittedUris, <String>[targetFile.uri.toString()]);
    });

    test('preserves existing file and cleans temp file when download throws', () async {
      final targetFile = File('${supportDir.path}/bike_spots.geojson');
      await targetFile.writeAsString('{"version":"stable-local"}');

      remoteDataSource
        ..remoteTimestamp = DateTime.utc(2026, 5, 3)
        ..onDownload = (dest) async {
          await dest.writeAsString('partial corrupt bytes');
          throw const SocketException('offline');
        };

      final repo = createRepository();
      addTearDown(repo.dispose);
      final emittedUris = <String>[];
      final sub = repo.onSpotsUpdated.listen(emittedUris.add);
      addTearDown(sub.cancel);

      final updated = await repo.syncRemoteSpotsInBackground();
      await pumpEventQueue();

      final downloadTemp = File('${supportDir.path}/bike_spots.geojson.download.tmp');

      expect(updated, isFalse);
      expect(await targetFile.readAsString(), '{"version":"stable-local"}');
      expect(await downloadTemp.exists(), isFalse);
      expect(emittedUris, isEmpty);
    });

    test('cleans up legacy parking_spots.db once and clears timestamp only when DB existed', () async {
      final timestamp = DateTime.utc(2026, 5, 1, 12, 0, 0);
      SharedPreferences.setMockInitialValues(<String, Object>{
        'last_updated_timestamp': timestamp.toIso8601String(),
      });
      final legacyDb = File('${docsDir.path}/parking_spots.db');
      await legacyDb.writeAsString('sqlite-legacy');
      final targetFile = File('${supportDir.path}/bike_spots.geojson');
      await targetFile.writeAsString('{"version":1}');

      remoteDataSource
        ..remoteTimestamp = timestamp
        ..onDownload = (dest) async {
          await dest.writeAsString('{"version":2}');
        };

      final repo = createRepository();
      addTearDown(repo.dispose);

      // First sync finds legacy DB -> deletes DB, clears timestamp, and downloads fresh GeoJSON.
      final firstResult = await repo.syncRemoteSpotsInBackground();
      expect(firstResult, isTrue);
      expect(deletedDbPaths, <String>[legacyDb.path]);
      expect(await legacyDb.exists(), isFalse);
      expect(remoteDataSource.downloadCallCount, 1);

      // Second sync skips legacy cleanup and sees matching persisted timestamp.
      final secondResult = await repo.syncRemoteSpotsInBackground();
      expect(secondResult, isFalse);
      expect(deletedDbPaths, hasLength(1));
      expect(remoteDataSource.downloadCallCount, 1);
    });

    test('preserves last_updated_timestamp when legacy parking_spots.db is absent', () async {
      final timestamp = DateTime.utc(2026, 5, 1, 12, 0, 0);
      SharedPreferences.setMockInitialValues(<String, Object>{
        'last_updated_timestamp': timestamp.toIso8601String(),
      });
      final targetFile = File('${supportDir.path}/bike_spots.geojson');
      await targetFile.writeAsString('{"version":1}');
      remoteDataSource.remoteTimestamp = timestamp;

      final repo = createRepository();
      addTearDown(repo.dispose);

      final updated = await repo.syncRemoteSpotsInBackground();
      final prefs = await SharedPreferences.getInstance();

      expect(updated, isFalse);
      expect(deletedDbPaths, isEmpty);
      expect(remoteDataSource.downloadCallCount, 0);
      expect(
        prefs.getString('last_updated_timestamp'),
        timestamp.toIso8601String(),
      );
    });

    test('deduplicates concurrent sync calls and ignores late completion after dispose', () async {
      final downloadStarted = Completer<void>();
      final releaseDownload = Completer<void>();
      remoteDataSource
        ..remoteTimestamp = DateTime.utc(2026, 5, 4)
        ..onDownload = (dest) async {
          downloadStarted.complete();
          await releaseDownload.future;
          await dest.writeAsString('{"concurrent":true}');
        };

      final repo = createRepository();
      final future1 = repo.syncRemoteSpotsInBackground();
      final future2 = repo.syncRemoteSpotsInBackground();

      await downloadStarted.future;
      expect(remoteDataSource.metadataCallCount, 1);
      expect(remoteDataSource.downloadCallCount, 1);

      repo.dispose();
      releaseDownload.complete();

      expect(await future1, isTrue);
      expect(await future2, isTrue);
    });
  });
}
