import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:bikespotnyc/core/data/spots_repository.dart';
import 'package:bikespotnyc/core/models/spot_filter.dart';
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
    await destination.writeAsString(
      '{"type":"FeatureCollection","features":[]}',
    );
  }
}

ByteData _utf8ByteData(String value) {
  final bytes = Uint8List.fromList(utf8.encode(value));
  return ByteData.sublistView(bytes);
}

String _sampleFeatureCollection({
  String tag = 'v1',
  bool includeExtraCorralByRackType = true,
}) {
  final features = <Map<String, Object?>>[
    <String, Object?>{
      'type': 'Feature',
      'geometry': <String, Object?>{
        'type': 'Point',
        'coordinates': <double>[-74.004198, 40.742924],
      },
      'properties': <String, Object?>{
        'site_id': '$tag-CORRAL-1',
        'borough': 'MN',
        'program': 'Bike Corral',
        'racktype': 'Bike Corral',
        'latitude': '40.742924',
        'longitude': '-74.004198',
      },
    },
    if (includeExtraCorralByRackType)
      <String, Object?>{
        'type': 'Feature',
        'geometry': <String, Object?>{
          'type': 'Point',
          'coordinates': <double>[-73.985, 40.689],
        },
        'properties': <String, Object?>{
          'site_id': '$tag-CORRAL-2',
          'borough': 'BK',
          'program': 'Bike Racks',
          'racktype': 'In-Street Corral',
          'latitude': '40.689',
          'longitude': '-73.985',
        },
      },
    <String, Object?>{
      'type': 'Feature',
      'geometry': <String, Object?>{
        'type': 'Point',
        'coordinates': <double>[-74.004197, 40.756616],
      },
      'properties': <String, Object?>{
        'site_id': '$tag-RACK-1',
        'borough': 'MN',
        'program': 'Bike Racks',
        'racktype': 'Large Hoop',
        'latitude': '40.756616',
        'longitude': '-74.004197',
      },
    },
    <String, Object?>{
      'type': 'Feature',
      'geometry': <String, Object?>{
        'type': 'Point',
        'coordinates': <double>[-73.951, 40.718],
      },
      'properties': <String, Object?>{
        'site_id': '$tag-RACK-2',
        'borough': 'BK',
        'program': 'Bike Racks',
        'racktype': 'U Rack',
        'latitude': '40.718',
        'longitude': '-73.951',
      },
    },
  ];
  return jsonEncode(<String, Object?>{
    'type': 'FeatureCollection',
    'datasetTag': tag,
    'features': features,
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempRoot;
  late Directory supportDir;
  late Directory docsDir;
  late _FakeRemoteSpotsDataSource remoteDataSource;

  setUp(() async {
    tempRoot = await Directory.systemTemp.createTemp('spots_repo_filter_test_');
    supportDir = Directory('${tempRoot.path}/support')..createSync();
    docsDir = Directory('${tempRoot.path}/docs')..createSync();
    remoteDataSource = _FakeRemoteSpotsDataSource();
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  tearDown(() async {
    if (await tempRoot.exists()) {
      await tempRoot.delete(recursive: true);
    }
  });

  SpotsRepository createRepository({
    Future<ByteData> Function(String key)? assetLoader,
    Future<void> Function(
      String sourcePath,
      String tempPath,
      SpotFilter filter,
    )?
    filterFileWriter,
  }) {
    return SpotsRepository(
      supportDirProvider: () async => supportDir,
      documentsDirProvider: () async => docsDir,
      assetLoader:
          assetLoader ?? (_) async => _utf8ByteData(_sampleFeatureCollection()),
      prefsProvider: SharedPreferences.getInstance,
      remoteDataSource: remoteDataSource,
      databaseDeleter: (_) async {},
      filterFileWriter: filterFileWriter,
    );
  }

  group('SpotFilter predicate & metadata', () {
    test('exposes expected wire values, pill labels, and semantics labels', () {
      expect(SpotFilter.all.wireValue, 'all');
      expect(SpotFilter.all.label, 'All');
      expect(SpotFilter.all.semanticsLabel, 'All bike parking spots');
      expect(SpotFilter.all.showsRegularLayer, isTrue);
      expect(SpotFilter.all.showsSecureLayer, isTrue);
      expect(SpotFilter.all.showsShelteredSubcategories, isFalse);
      expect(SpotFilter.all.isSecureOnlyOverlay, isFalse);

      expect(SpotFilter.shelteredOnly.wireValue, 'sheltered');
      expect(SpotFilter.shelteredOnly.label, 'Sheltered');
      expect(
        SpotFilter.shelteredOnly.semanticsLabel,
        'Sheltered bike parking only',
      );
      expect(SpotFilter.shelteredOnly.showsRegularLayer, isFalse);
      expect(SpotFilter.shelteredOnly.showsSecureLayer, isTrue);
      expect(SpotFilter.shelteredOnly.showsShelteredSubcategories, isTrue);
      expect(SpotFilter.shelteredOnly.isSecureOnlyOverlay, isTrue);

      expect(SpotFilter.garagesOnly.wireValue, 'garages');
      expect(SpotFilter.garagesOnly.label, 'Garages');
      expect(
        SpotFilter.garagesOnly.semanticsLabel,
        'Indoor parking garages only',
      );
      expect(SpotFilter.garagesOnly.showsRegularLayer, isFalse);
      expect(SpotFilter.garagesOnly.showsSecureLayer, isTrue);
      expect(SpotFilter.garagesOnly.showsShelteredSubcategories, isFalse);
      expect(SpotFilter.garagesOnly.isSecureOnlyOverlay, isTrue);

      expect(SpotFilter.corralsOnly.wireValue, 'corrals');
      expect(SpotFilter.corralsOnly.label, 'Bike Corrals');
      expect(SpotFilter.corralsOnly.semanticsLabel, 'Bike Corrals only');
      expect(SpotFilter.corralsOnly.showsRegularLayer, isTrue);
      expect(SpotFilter.corralsOnly.showsSecureLayer, isFalse);

      expect(SpotFilter.sidewalkRacksOnly.wireValue, 'racks');
      expect(SpotFilter.sidewalkRacksOnly.label, 'Sidewalk Racks');
      expect(
        SpotFilter.sidewalkRacksOnly.semanticsLabel,
        'Sidewalk Racks only',
      );
      expect(SpotFilter.sidewalkRacksOnly.showsRegularLayer, isTrue);
      expect(SpotFilter.sidewalkRacksOnly.showsSecureLayer, isFalse);
    });

    test(
      'identifies Bike Corrals via program or racktype and treats sidewalk racks as exact complement',
      () {
        final corralByProgram = <String, Object?>{
          'program': ' Bike Corral ',
          'racktype': 'Other',
        };
        final corralByRackType = <String, Object?>{
          'program': 'Bike Racks',
          'racktype': 'custom corral',
        };
        final sidewalkRack = <String, Object?>{
          'program': 'Bike Racks',
          'racktype': 'Large Hoop',
        };

        expect(SpotFilter.isBikeCorralProperties(corralByProgram), isTrue);
        expect(SpotFilter.isBikeCorralProperties(corralByRackType), isTrue);
        expect(SpotFilter.isBikeCorralProperties(sidewalkRack), isFalse);
        expect(SpotFilter.isBikeCorralProperties(null), isFalse);
        expect(SpotFilter.isBikeCorralFeature(null), isFalse);
        expect(
          SpotFilter.isBikeCorralFeature(<String, Object?>{
            'properties': 'bad',
          }),
          isFalse,
        );

        for (final props in <Map<String, Object?>?>[
          corralByProgram,
          corralByRackType,
          sidewalkRack,
          null,
        ]) {
          expect(SpotFilter.all.matchesProperties(props), isTrue);
          expect(
            SpotFilter.sidewalkRacksOnly.matchesProperties(props),
            !SpotFilter.corralsOnly.matchesProperties(props),
          );
        }
      },
    );
  });

  group('SpotsRepository.getGeoJsonUriForFilter', () {
    test(
      'SpotFilter.all delegates to getInitialGeoJsonUri without network calls',
      () async {
        final repo = createRepository();
        addTearDown(repo.dispose);

        final uri = await repo.getGeoJsonUriForFilter(SpotFilter.all);
        final baseFile = File('${supportDir.path}/bike_spots.geojson');

        expect(uri, baseFile.uri.toString());
        expect(await baseFile.exists(), isTrue);
        expect(remoteDataSource.metadataCallCount, 0);
        expect(remoteDataSource.downloadCallCount, 0);
      },
    );

    test(
      'splits corralsOnly and sidewalkRacksOnly in Isolate.run offline and writes atomically',
      () async {
        final repo = createRepository();
        addTearDown(repo.dispose);

        final corralsUri = await repo.getGeoJsonUriForFilter(
          SpotFilter.corralsOnly,
        );
        final racksUri = await repo.getGeoJsonUriForFilter(
          SpotFilter.sidewalkRacksOnly,
        );

        final corralsFile = File(
          '${supportDir.path}/bike_spots_corrals.geojson',
        );
        final racksFile = File('${supportDir.path}/bike_spots_racks.geojson');
        final corralsTemp = File('${corralsFile.path}.filter.tmp');
        final racksTemp = File('${racksFile.path}.filter.tmp');

        expect(corralsUri, corralsFile.uri.toString());
        expect(racksUri, racksFile.uri.toString());
        expect(await corralsFile.exists(), isTrue);
        expect(await racksFile.exists(), isTrue);
        expect(await corralsTemp.exists(), isFalse);
        expect(await racksTemp.exists(), isFalse);
        expect(remoteDataSource.metadataCallCount, 0);
        expect(remoteDataSource.downloadCallCount, 0);

        final corralsJson =
            jsonDecode(await corralsFile.readAsString())
                as Map<String, dynamic>;
        final racksJson =
            jsonDecode(await racksFile.readAsString()) as Map<String, dynamic>;

        expect(corralsJson['datasetTag'], 'v1');
        expect(racksJson['datasetTag'], 'v1');

        final corralFeatures = corralsJson['features'] as List<dynamic>;
        final rackFeatures = racksJson['features'] as List<dynamic>;

        expect(
          corralFeatures
              .map((f) => (f as Map<String, dynamic>)['properties']['site_id'])
              .toList(),
          <String>['v1-CORRAL-1', 'v1-CORRAL-2'],
        );
        expect(
          rackFeatures
              .map((f) => (f as Map<String, dynamic>)['properties']['site_id'])
              .toList(),
          <String>['v1-RACK-1', 'v1-RACK-2'],
        );
      },
    );

    test(
      'splits real bundled assets/spots.geojson cleanly into Bike Corrals and Sidewalk Racks',
      () async {
        final bundledFile = File('assets/spots.geojson');
        if (!await bundledFile.exists()) {
          return;
        }
        final bytes = await bundledFile.readAsBytes();
        final rawJson = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
        final totalFeatures = (rawJson['features'] as List<dynamic>).length;

        final repo = createRepository(
          assetLoader: (_) async => ByteData.sublistView(bytes),
        );
        addTearDown(repo.dispose);

        final corralsUri = await repo.getGeoJsonUriForFilter(
          SpotFilter.corralsOnly,
        );
        final racksUri = await repo.getGeoJsonUriForFilter(
          SpotFilter.sidewalkRacksOnly,
        );

        final corralsJson =
            jsonDecode(await File.fromUri(Uri.parse(corralsUri)).readAsString())
                as Map<String, dynamic>;
        final racksJson =
            jsonDecode(await File.fromUri(Uri.parse(racksUri)).readAsString())
                as Map<String, dynamic>;

        final corralCount = (corralsJson['features'] as List<dynamic>).length;
        final rackCount = (racksJson['features'] as List<dynamic>).length;
        expect(corralCount, greaterThanOrEqualTo(400));
        expect(rackCount, greaterThanOrEqualTo(35000));
        expect(corralCount + rackCount, totalFeatures);
      },
    );

    test(
      'returns cached derived file immediately on warm cache hit without re-parsing',
      () async {
        final cachedCorrals = File(
          '${supportDir.path}/bike_spots_corrals.geojson',
        );
        await cachedCorrals.writeAsString(
          '{"type":"FeatureCollection","features":[{"cached":true}]}',
        );

        var assetLoadCount = 0;
        var writerCallCount = 0;
        final repo = createRepository(
          assetLoader: (_) async {
            assetLoadCount++;
            return _utf8ByteData(_sampleFeatureCollection());
          },
          filterFileWriter: (_, _, _) async {
            writerCallCount++;
          },
        );
        addTearDown(repo.dispose);

        final uri = await repo.getGeoJsonUriForFilter(SpotFilter.corralsOnly);

        expect(uri, cachedCorrals.uri.toString());
        expect(assetLoadCount, 0);
        expect(writerCallCount, 0);
        expect(
          await cachedCorrals.readAsString(),
          '{"type":"FeatureCollection","features":[{"cached":true}]}',
        );
      },
    );

    test(
      'rebuilds derived cache when existing derived file is empty',
      () async {
        final emptyCorrals = File(
          '${supportDir.path}/bike_spots_corrals.geojson',
        );
        await emptyCorrals.writeAsString('');

        final repo = createRepository();
        addTearDown(repo.dispose);

        final uri = await repo.getGeoJsonUriForFilter(SpotFilter.corralsOnly);
        expect(uri, emptyCorrals.uri.toString());

        final decoded =
            jsonDecode(await emptyCorrals.readAsString())
                as Map<String, dynamic>;
        expect((decoded['features'] as List<dynamic>), hasLength(2));
      },
    );

    test(
      'cleans up .filter.tmp and avoids corrupt target when base GeoJSON is invalid',
      () async {
        final baseFile = File('${supportDir.path}/bike_spots.geojson');
        await baseFile.writeAsString('{invalid json');

        final repo = createRepository();
        addTearDown(repo.dispose);

        await expectLater(
          repo.getGeoJsonUriForFilter(SpotFilter.corralsOnly),
          throwsFormatException,
        );

        final corralsFile = File(
          '${supportDir.path}/bike_spots_corrals.geojson',
        );
        final corralsTemp = File('${corralsFile.path}.filter.tmp');
        expect(await corralsFile.exists(), isFalse);
        expect(await corralsTemp.exists(), isFalse);
      },
    );

    test('deduplicates concurrent calls for the same filter', () async {
      final writerStarted = Completer<void>();
      final releaseWriter = Completer<void>();
      var writerCalls = 0;

      final repo = createRepository(
        filterFileWriter: (sourcePath, tempPath, filter) async {
          writerCalls++;
          writerStarted.complete();
          await releaseWriter.future;
          await File(tempPath).writeAsString(
            '{"type":"FeatureCollection","features":[{"dedup":true}]}',
            flush: true,
          );
        },
      );
      addTearDown(repo.dispose);

      final future1 = repo.getGeoJsonUriForFilter(SpotFilter.corralsOnly);
      final future2 = repo.getGeoJsonUriForFilter(SpotFilter.corralsOnly);

      await writerStarted.future;
      expect(writerCalls, 1);

      releaseWriter.complete();
      final results = await Future.wait<String>(<Future<String>>[
        future1,
        future2,
      ]);

      expect(results[0], results[1]);
      expect(writerCalls, 1);
    });

    test(
      'invalidates derived caches on successful background sync before emitting onSpotsUpdated',
      () async {
        final repo = createRepository();
        addTearDown(repo.dispose);

        await repo.getGeoJsonUriForFilter(SpotFilter.corralsOnly);
        await repo.getGeoJsonUriForFilter(SpotFilter.sidewalkRacksOnly);

        final corralsFile = File(
          '${supportDir.path}/bike_spots_corrals.geojson',
        );
        final racksFile = File('${supportDir.path}/bike_spots_racks.geojson');
        expect(await corralsFile.exists(), isTrue);
        expect(await racksFile.exists(), isTrue);

        var corralsExistedWhenEmitted = true;
        var racksExistedWhenEmitted = true;
        final sub = repo.onSpotsUpdated.listen((_) {
          corralsExistedWhenEmitted = corralsFile.existsSync();
          racksExistedWhenEmitted = racksFile.existsSync();
        });
        addTearDown(sub.cancel);

        remoteDataSource
          ..remoteTimestamp = DateTime.utc(2026, 12, 16, 12)
          ..onDownload = (dest) async {
            await dest.writeAsString(
              _sampleFeatureCollection(
                tag: 'v2',
                includeExtraCorralByRackType: false,
              ),
              flush: true,
            );
          };

        final updated = await repo.syncRemoteSpotsInBackground();
        await pumpEventQueue();

        expect(updated, isTrue);
        expect(corralsExistedWhenEmitted, isFalse);
        expect(racksExistedWhenEmitted, isFalse);

        final rebuiltUri = await repo.getGeoJsonUriForFilter(
          SpotFilter.corralsOnly,
        );
        final rebuiltJson =
            jsonDecode(await File.fromUri(Uri.parse(rebuiltUri)).readAsString())
                as Map<String, dynamic>;
        expect(rebuiltJson['datasetTag'], 'v2');
        final rebuiltFeatures = rebuiltJson['features'] as List<dynamic>;
        expect(rebuiltFeatures, hasLength(1));
        expect(
          (rebuiltFeatures.single
              as Map<String, dynamic>)['properties']['site_id'],
          'v2-CORRAL-1',
        );
      },
    );

    test('preserves cached derived files when background sync fails', () async {
      final repo = createRepository();
      addTearDown(repo.dispose);

      await repo.getGeoJsonUriForFilter(SpotFilter.corralsOnly);
      final corralsFile = File('${supportDir.path}/bike_spots_corrals.geojson');
      final originalContents = await corralsFile.readAsString();

      remoteDataSource
        ..remoteTimestamp = DateTime.utc(2026, 12, 17)
        ..onDownload = (dest) async {
          await dest.writeAsString('partial');
          throw const SocketException('offline');
        };

      final updated = await repo.syncRemoteSpotsInBackground();

      expect(updated, isFalse);
      expect(await corralsFile.exists(), isTrue);
      expect(await corralsFile.readAsString(), originalContents);
    });

    test(
      'discards stale in-flight filter output and rebuilds when sync replaces base GeoJSON mid-flight',
      () async {
        final v1Started = Completer<void>();
        final releaseV1 = Completer<void>();
        var invocationCount = 0;

        final repo = createRepository(
          filterFileWriter: (sourcePath, tempPath, filter) async {
            invocationCount++;
            final sourceJson =
                jsonDecode(await File(sourcePath).readAsString())
                    as Map<String, dynamic>;
            final tag = sourceJson['datasetTag'];
            if (invocationCount == 1) {
              v1Started.complete();
              await releaseV1.future;
            }
            await File(tempPath).writeAsString(
              jsonEncode(<String, Object?>{
                'type': 'FeatureCollection',
                'datasetTag': tag,
                'features': <Object?>[
                  <String, Object?>{
                    'properties': <String, Object?>{'site_id': '$tag-CORRAL-1'},
                  },
                ],
              }),
              flush: true,
            );
          },
        );
        addTearDown(repo.dispose);

        final filterFuture = repo.getGeoJsonUriForFilter(
          SpotFilter.corralsOnly,
        );
        await v1Started.future;

        remoteDataSource
          ..remoteTimestamp = DateTime.utc(2026, 12, 18)
          ..onDownload = (dest) async {
            await dest.writeAsString(
              _sampleFeatureCollection(tag: 'v2'),
              flush: true,
            );
          };

        final synced = await repo.syncRemoteSpotsInBackground();
        expect(synced, isTrue);

        // Now allow stale v1 derivation to complete; repository must discard v1
        // and rebuild against v2.
        releaseV1.complete();

        final resultUri = await filterFuture;
        final corralsJson =
            jsonDecode(await File.fromUri(Uri.parse(resultUri)).readAsString())
                as Map<String, dynamic>;

        expect(invocationCount, 2);
        expect(corralsJson['datasetTag'], 'v2');
        expect(
          File(
            '${supportDir.path}/bike_spots_corrals.geojson.filter.tmp',
          ).existsSync(),
          isFalse,
        );
      },
    );
  });
}
