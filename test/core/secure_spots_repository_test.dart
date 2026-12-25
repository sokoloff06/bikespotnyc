import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:bikespotnyc/core/data/secure_spots_repository.dart';
import 'package:bikespotnyc/core/data/spots_repository.dart';
import 'package:bikespotnyc/core/models/rack_type.dart';
import 'package:bikespotnyc/core/models/secure_spot.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeRemoteDataSource implements RemoteSpotsDataSource {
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
  return ByteData.sublistView(Uint8List.fromList(utf8.encode(value)));
}

String _sampleSecureCollection({String tag = 'v1'}) {
  return jsonEncode(<String, Object?>{
    'type': 'FeatureCollection',
    'datasetTag': tag,
    'features': <Map<String, Object?>>[
      <String, Object?>{
        'type': 'Feature',
        'geometry': <String, Object?>{
          'type': 'Point',
          'coordinates': <double>[-73.9776, 40.6844],
        },
        'properties': <String, Object?>{
          'secure_id': '$tag-pod-1',
          'name': 'Oonee Pod — Atlantic Terminal',
          'operator': 'Oonee',
          'security_tier': 'enclosed_pod',
          'address': '625 Atlantic Ave, Brooklyn, NY 11217',
          'borough': 'Brooklyn',
          'neighborhood': 'Fort Greene',
          'capacity': 20,
          'ebike_allowed': true,
          'charging_available': false,
          'booking_url': 'https://www.oonee.us',
        },
      },
      <String, Object?>{
        'type': 'Feature',
        'geometry': <String, Object?>{
          'type': 'Point',
          'coordinates': <double>[-73.981096, 40.689851],
        },
        'properties': <String, Object?>{
          'secure_id': '$tag-shelter-1',
          'name': 'DOT Bike Shelter — Dekalb Ave',
          'operator': 'NYC DOT / JCDecaux',
          'security_tier': 'covered_shelter',
          'address': 'Dekalb Ave & Flatbush Ave, Brooklyn, NY',
          'borough': 'Brooklyn',
          'capacity': 8,
          'ebike_allowed': true,
          'charging_available': false,
        },
      },
      <String, Object?>{
        'type': 'Feature',
        'geometry': <String, Object?>{
          'type': 'Point',
          'coordinates': <double>[-73.84731, 40.724968],
        },
        'properties': <String, Object?>{
          'secure_id': '$tag-garage-1',
          'name': 'Carmel Garage, INC.',
          'operator': 'Carmel Garage, INC.',
          'security_tier': 'staffed_garage',
          'address': '6861 Yellowstone Blvd, Queens, NY 11375',
          'borough': 'Queens',
          'capacity': 8,
          'contact_phone': '718-544-2322',
          'ebike_allowed': null,
          'charging_available': false,
        },
      },
    ],
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempRoot;
  late Directory supportDir;
  late _FakeRemoteDataSource remoteDataSource;

  setUp(() async {
    tempRoot = await Directory.systemTemp.createTemp('secure_spots_repo_test_');
    supportDir = Directory('${tempRoot.path}/support')..createSync();
    remoteDataSource = _FakeRemoteDataSource();
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  tearDown(() async {
    if (await tempRoot.exists()) {
      await tempRoot.delete(recursive: true);
    }
  });

  SecureSpotsRepository createRepo({
    Future<ByteData> Function(String key)? assetLoader,
    Future<void> Function(String, String, SecurityTier)? filterFileWriter,
  }) {
    return SecureSpotsRepository(
      supportDirProvider: () async => supportDir,
      assetLoader:
          assetLoader ?? (_) async => _utf8ByteData(_sampleSecureCollection()),
      prefsProvider: SharedPreferences.getInstance,
      remoteDataSource: remoteDataSource,
      filterFileWriter: filterFileWriter,
    );
  }

  group('SecureSpot model', () {
    test('parses geometry fallback, string numbers, booleans, and converts to ParkingSpot', () {
      final spot = SecureSpot.fromJson(
        <String, dynamic>{
          'secure_id': 'oonee-1',
          'name': 'Oonee Pod — Test',
          'operator': 'Oonee',
          'security_tier': 'enclosed_pod',
          'address': '100 Main St',
          'borough': 'Brooklyn',
          'neighborhood': 'DUMBO',
          'capacity': '20',
          'ebike_allowed': 'true',
          'charging_available': 1,
          'booking_url': 'https://www.oonee.us',
        },
        geometry: <String?, Object?>{
          'type': 'Point',
          'coordinates': <Object?>['-73.988', '40.703'],
        },
      );

      expect(spot.secureId, 'oonee-1');
      expect(spot.securityTier, SecurityTier.enclosedPod);
      expect(spot.latitude, closeTo(40.703, 1e-6));
      expect(spot.longitude, closeTo(-73.988, 1e-6));
      expect(spot.capacity, 20);
      expect(spot.ebikeAllowed, isTrue);
      expect(spot.chargingAvailable, isTrue);

      final roundTrip = SecureSpot.fromJson(spot.toJson());
      expect(roundTrip.secureId, 'oonee-1');
      expect(roundTrip.bookingUrl, 'https://www.oonee.us');

      final asParking = spot.toParkingSpot();
      expect(asParking.siteId, 'oonee-1');
      expect(asParking.borough, 'Brooklyn');
      expect(asParking.rackType, RackType.other);
      expect(asParking.program, 'Enclosed Pod');
      expect(asParking.ifoAddress, 'Oonee Pod — Test');
    });

    test('SecurityTier parsing defaults safely on unknown values', () {
      expect(SecurityTier.tryParse('enclosed_pod'), SecurityTier.enclosedPod);
      expect(SecurityTier.tryParse('staffed_garage'), SecurityTier.staffedGarage);
      expect(SecurityTier.tryParse('covered_shelter'), SecurityTier.coveredShelter);
      expect(SecurityTier.tryParse('unknown'), isNull);
      expect(SecurityTier.fromString('unknown'), SecurityTier.coveredShelter);
    });
  });

  group('SecureSpotsRepository offline-first & sync', () {
    test('seeds bundled asset atomically on cold start with zero network calls', () async {
      final repo = createRepo();
      addTearDown(repo.dispose);

      final uri = await repo.getInitialGeoJsonUri();
      final target = File('${supportDir.path}/secure_parking.geojson');
      final seedTemp = File('${supportDir.path}/secure_parking.geojson.seed.tmp');

      expect(uri, target.uri.toString());
      expect(await target.exists(), isTrue);
      expect(await seedTemp.exists(), isFalse);
      expect(remoteDataSource.metadataCallCount, 0);
      expect(remoteDataSource.downloadCallCount, 0);
    });

    test('filters tiers offline in Isolate.run, deduplicates concurrent calls, and supports findById', () async {
      final repo = createRepo();
      addTearDown(repo.dispose);

      final results = await Future.wait<String>(<Future<String>>[
        repo.getGeoJsonUriForTier(SecurityTier.enclosedPod),
        repo.getGeoJsonUriForTier(SecurityTier.enclosedPod),
        repo.getGeoJsonUriForTier(SecurityTier.staffedGarage),
      ]);

      expect(results[0], results[1]);
      final podsJson =
          jsonDecode(await File.fromUri(Uri.parse(results[0])).readAsString())
              as Map<String, dynamic>;
      expect((podsJson['features'] as List<dynamic>), hasLength(1));
      expect(
        ((podsJson['features'] as List<dynamic>).single
            as Map<String, dynamic>)['properties']['secure_id'],
        'v1-pod-1',
      );

      final garagesJson =
          jsonDecode(await File.fromUri(Uri.parse(results[2])).readAsString())
              as Map<String, dynamic>;
      expect(
        ((garagesJson['features'] as List<dynamic>).single
            as Map<String, dynamic>)['properties']['secure_id'],
        'v1-garage-1',
      );

      final found = await repo.findById('v1-pod-1');
      expect(found, isNotNull);
      expect(found!.operator, 'Oonee');
      expect(await repo.findById('missing-id'), isNull);
    });

    test('getGeoJsonUriForSheltered returns only pods and shelters, supports subTier, and invalidates on sync', () async {
      final repo = createRepo();
      addTearDown(repo.dispose);

      final shelteredUri = await repo.getGeoJsonUriForSheltered();
      final shelteredJson =
          jsonDecode(
                await File.fromUri(Uri.parse(shelteredUri)).readAsString(),
              )
              as Map<String, dynamic>;
      final shelteredIds = (shelteredJson['features'] as List<dynamic>)
          .map(
            (f) =>
                (f as Map<String, dynamic>)['properties']['secure_id']
                    as String,
          )
          .toList();
      expect(shelteredIds, <String>['v1-pod-1', 'v1-shelter-1']);
      expect(shelteredIds, isNot(contains('v1-garage-1')));

      final podsOnlyUri = await repo.getGeoJsonUriForSheltered(
        subTier: SecurityTier.enclosedPod,
      );
      final podsJson =
          jsonDecode(await File.fromUri(Uri.parse(podsOnlyUri)).readAsString())
              as Map<String, dynamic>;
      expect(
        (podsJson['features'] as List<dynamic>)
            .map(
              (f) => (f as Map<String, dynamic>)['properties']['secure_id'],
            )
            .toList(),
        <String>['v1-pod-1'],
      );

      final sheltersOnlyUri = await repo.getGeoJsonUriForSheltered(
        subTier: SecurityTier.coveredShelter,
      );
      final sheltersJson =
          jsonDecode(
                await File.fromUri(Uri.parse(sheltersOnlyUri)).readAsString(),
              )
              as Map<String, dynamic>;
      expect(
        (sheltersJson['features'] as List<dynamic>)
            .map(
              (f) => (f as Map<String, dynamic>)['properties']['secure_id'],
            )
            .toList(),
        <String>['v1-shelter-1'],
      );

      remoteDataSource
        ..remoteTimestamp = DateTime.utc(2026, 12, 25, 16, 0)
        ..onDownload = (dest) async {
          await dest.writeAsString(
            _sampleSecureCollection(tag: 'v2'),
            flush: true,
          );
        };
      expect(await repo.syncRemoteSpotsInBackground(), isTrue);

      final refreshedUri = await repo.getGeoJsonUriForSheltered();
      final refreshedJson =
          jsonDecode(
                await File.fromUri(Uri.parse(refreshedUri)).readAsString(),
              )
              as Map<String, dynamic>;
      expect(
        (refreshedJson['features'] as List<dynamic>)
            .map(
              (f) => (f as Map<String, dynamic>)['properties']['secure_id'],
            )
            .toList(),
        <String>['v2-pod-1', 'v2-shelter-1'],
      );
    });

    test('syncs newer remote GeoJSON atomically, invalidates tier cache and index, and skips matching timestamp', () async {
      final repo = createRepo();
      addTearDown(repo.dispose);

      await repo.getGeoJsonUriForTier(SecurityTier.enclosedPod);
      expect(await repo.findById('v1-pod-1'), isNotNull);

      final emitted = <String>[];
      final sub = repo.onSecureSpotsUpdated.listen(emitted.add);
      addTearDown(sub.cancel);

      final ts = DateTime.utc(2026, 12, 25, 14, 0);
      remoteDataSource
        ..remoteTimestamp = ts
        ..onDownload = (dest) async {
          await dest.writeAsString(
            _sampleSecureCollection(tag: 'v2'),
            flush: true,
          );
        };

      final updated = await repo.syncRemoteSpotsInBackground();
      await pumpEventQueue();
      expect(updated, isTrue);
      expect(emitted, hasLength(1));
      expect(await repo.findById('v1-pod-1'), isNull);
      expect(await repo.findById('v2-pod-1'), isNotNull);

      // Second sync with same timestamp skips download.
      final skipped = await repo.syncRemoteSpotsInBackground();
      expect(skipped, isFalse);
      expect(remoteDataSource.downloadCallCount, 1);

      // Failed download preserves cached file.
      remoteDataSource
        ..remoteTimestamp = ts.add(const Duration(hours: 1))
        ..onDownload = (dest) async {
          await dest.writeAsString('partial');
          throw const SocketException('offline');
        };
      expect(await repo.syncRemoteSpotsInBackground(), isFalse);
      expect(await repo.findById('v2-pod-1'), isNotNull);
    });

    test('validates real bundled assets/secure_spots.geojson contains all 3 tiers and valid NYC coordinates', () async {
      final assetFile = File('assets/secure_spots.geojson');
      expect(await assetFile.exists(), isTrue);
      final raw = await assetFile.readAsString();
      expect(raw.length, greaterThan(1000));

      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final features = decoded['features'] as List<dynamic>;
      expect(features.length, greaterThanOrEqualTo(1000));

      final tierCounts = <SecurityTier, int>{};
      for (final rawFeature in features) {
        final feature = rawFeature as Map<String, dynamic>;
        final props = feature['properties'] as Map<String, dynamic>;
        final geom = feature['geometry'] as Map<String, dynamic>;
        final spot = SecureSpot.fromJson(props, geometry: geom);
        expect(spot.secureId, isNotEmpty);
        expect(spot.latitude, inInclusiveRange(40.47, 40.93));
        expect(spot.longitude, inInclusiveRange(-74.27, -73.68));
        tierCounts[spot.securityTier] = (tierCounts[spot.securityTier] ?? 0) + 1;
      }

      expect(tierCounts[SecurityTier.enclosedPod], greaterThanOrEqualTo(9));
      expect(tierCounts[SecurityTier.coveredShelter], greaterThanOrEqualTo(17));
      expect(tierCounts[SecurityTier.staffedGarage], greaterThanOrEqualTo(1000));
    });
  });
}
