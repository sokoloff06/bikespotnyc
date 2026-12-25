// ignore_for_file: invalid_use_of_visible_for_testing_member

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:bikespotnyc/core/analytics/analytics_service.dart';
import 'package:bikespotnyc/core/data/secure_spots_repository.dart';
import 'package:bikespotnyc/core/data/spots_repository.dart';
import 'package:bikespotnyc/core/models/parking_spot.dart';
import 'package:bikespotnyc/core/models/secure_spot.dart';
import 'package:bikespotnyc/core/models/spot_filter.dart';
import 'package:bikespotnyc/features/crowd_reports/crowd_report_service.dart';
import 'package:bikespotnyc/features/crowd_reports/models/spot_report_models.dart';
import 'package:bikespotnyc/features/crowd_reports/nyc_311_tickets_repository.dart';
import 'package:bikespotnyc/features/map/parking_map_screen.dart';
import 'package:bikespotnyc/features/map/widgets/spot_filter_bar.dart';
import 'package:bikespotnyc/features/review_prompt/review_prompt_service.dart';
import 'package:bikespotnyc/features/saved_spots/saved_spots_repository.dart';
import 'package:bikespotnyc/features/secure_parking/widgets/secure_spot_details_sheet.dart';
import 'package:bikespotnyc/features/spot_details/widgets/spot_details_sheet.dart';
import 'package:bikespotnyc/firebase_options.dart';
import 'package:bikespotnyc/main.dart';
import 'package:firebase_core/firebase_core.dart';
// ignore: deprecated_member_use
import 'package:flutter/cupertino.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart' as mapbox;
import 'package:provider/provider.dart';

const String _kCorralSiteId = 'S.0032922';
const String _kDarkRackSiteId = 'S.0014286';
const String _kOoneePodId = 'oonee-union-square';
const int _kDriverPort = 8765;

class _OfflineOnlyRemoteSpotsDataSource implements RemoteSpotsDataSource {
  const _OfflineOnlyRemoteSpotsDataSource();

  @override
  Future<DateTime?> getRemoteUpdatedTimestamp() async => null;

  @override
  Future<void> downloadToFile(File destination) async {}
}

class _OfflineOnlyRemote311DataSource
    implements RemoteNyc311TicketsDataSource {
  const _OfflineOnlyRemote311DataSource();

  @override
  Future<DateTime?> getRemoteUpdatedTimestamp() async => null;

  @override
  Future<void> downloadToFile(File destination) async {}
}

class _DemoCrowdAuthAdapter implements CrowdAuthAdapter {
  const _DemoCrowdAuthAdapter();

  @override
  String? get currentUid => null;

  @override
  Future<String> ensureAnonymousUid() async => 'demo-screenshot-user';
}

class _DemoCrowdFirestoreAdapter implements CrowdFirestoreAdapter {
  const _DemoCrowdFirestoreAdapter();

  @override
  Future<Map<String, dynamic>?> getSummary(String siteId) async {
    if (siteId == _kCorralSiteId) {
      return <String, dynamic>{
        'siteId': siteId,
        'stillThereCount': 3,
        'missingCount': 0,
        'damagedCount': 0,
        'blockedCount': 0,
        'totalVotes': 3,
        'consensus': 'verified',
        'latestPhotoPath': '',
      };
    }
    return null;
  }

  @override
  Future<Map<String, dynamic>?> getUserVote(String siteId, String uid) async =>
      null;

  @override
  Future<void> upsertVote({
    required String siteId,
    required String uid,
    required SpotReportStatus status,
    required String photoPath,
    required bool dotReported,
    required bool isUpdate,
    required bool existingPhotoHidden,
  }) async {}

  @override
  Future<void> createPhotoFlag({
    required String siteId,
    required String photoUid,
    required String reporterUid,
    required PhotoFlagReason reason,
  }) async {}
}

class _DemoCrowdPhotoStorageAdapter implements CrowdPhotoStorageAdapter {
  const _DemoCrowdPhotoStorageAdapter();

  @override
  Future<String> uploadJpeg({
    required String storagePath,
    required Uint8List bytes,
  }) async => '';

  @override
  Future<String?> getDownloadUrl(String storagePath) async => null;
}

/// Standalone Flutter entrypoint for deterministic store screenshot capture.
///
/// Invoked locally via `scripts/capture_store_screenshots.py` without modifying
/// production application code under `lib/`.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (Firebase.apps.isEmpty) {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  }

  final reviewPromptService = ReviewPromptService();
  final analyticsService = AnalyticsService(sinks: const <AnalyticsSink>[]);
  final spotsRepository = SpotsRepository(
    remoteDataSource: const _OfflineOnlyRemoteSpotsDataSource(),
  );
  final secureSpotsRepository = SecureSpotsRepository(
    remoteDataSource: const _OfflineOnlyRemoteSpotsDataSource(),
  );
  final savedSpotsRepository = SavedSpotsRepository();
  final nyc311TicketsRepository = Nyc311TicketsRepository(
    remoteDataSource: const _OfflineOnlyRemote311DataSource(),
  );
  final crowdReportService = CrowdReportService(
    analytics: analyticsService,
    authAdapter: const _DemoCrowdAuthAdapter(),
    firestoreAdapter: const _DemoCrowdFirestoreAdapter(),
    photoStorageAdapter: const _DemoCrowdPhotoStorageAdapter(),
  );

  final spotsById = await _loadTargetSpots(<String>{
    _kCorralSiteId,
    _kDarkRackSiteId,
  });
  final targetPod = await secureSpotsRepository.findById(_kOoneePodId);

  final controller = _ScreenshotSceneController(
    spotsById: spotsById,
    targetPod: targetPod,
  );
  await controller.startServer();

  runApp(
    MultiProvider(
      providers: [
        Provider<ReviewPromptService>.value(value: reviewPromptService),
        Provider<AnalyticsService>.value(value: analyticsService),
        Provider<SpotsRepository>(
          create: (_) => spotsRepository,
          dispose: (_, repo) => repo.dispose(),
        ),
        Provider<SecureSpotsRepository>(
          create: (_) => secureSpotsRepository,
          dispose: (_, repo) => repo.dispose(),
        ),
        ChangeNotifierProvider<SavedSpotsRepository>.value(
          value: savedSpotsRepository,
        ),
        Provider<Nyc311TicketsRepository>.value(
          value: nyc311TicketsRepository,
        ),
        Provider<CrowdReportService>.value(value: crowdReportService),
      ],
      child: MyApp(
        reviewPromptService: reviewPromptService,
        analyticsService: analyticsService,
        home: ParkingMapScreen(
          spotsRepository: spotsRepository,
          secureSpotsRepository: secureSpotsRepository,
          savedSpotsRepository: savedSpotsRepository,
          crowdReportService: crowdReportService,
          nyc311TicketsRepository: nyc311TicketsRepository,
          androidTextureView: true,
          onSpotSelectorReady: (selector) {
            controller.selectSpot = selector;
          },
          onSecureSpotSelectorReady: (selector) {
            controller.selectSecureSpot = selector;
          },
          onMapReady: (map) {
            controller.mapboxMap = map;
          },
        ),
      ),
    ),
  );
}

Future<Map<String, ParkingSpot>> _loadTargetSpots(Set<String> targetIds) async {
  final raw = await rootBundle.loadString('assets/spots.geojson');
  return Isolate.run(() {
    final decoded = jsonDecode(raw) as Map<String, dynamic>;
    final features =
        (decoded['features'] as List<dynamic>?) ?? const <dynamic>[];

    final result = <String, ParkingSpot>{};
    for (final item in features) {
      if (item is! Map) continue;
      final props = item['properties'];
      if (props is! Map) continue;
      final siteId = props['site_id']?.toString().trim();
      if (siteId == null || !targetIds.contains(siteId)) continue;
      final rawGeom = item['geometry'];
      final geometry = rawGeom is Map
          ? rawGeom.map((k, v) => MapEntry<String?, Object?>(k?.toString(), v))
          : null;
      result[siteId] = ParkingSpot.fromJson(
        Map<String, dynamic>.from(props),
        geometry: geometry,
      );
      if (result.length == targetIds.length) break;
    }
    return result;
  });
}

class _ScreenshotSceneController {
  final Map<String, ParkingSpot> spotsById;
  final SecureSpot? targetPod;
  ValueSetter<ParkingSpot>? selectSpot;
  ValueSetter<SecureSpot>? selectSecureSpot;
  mapbox.MapboxMap? mapboxMap;

  _ScreenshotSceneController({
    required this.spotsById,
    required this.targetPod,
  });

  Future<void> startServer() async {
    final server = await HttpServer.bind(
      InternetAddress.anyIPv4,
      _kDriverPort,
      shared: true,
    );
    unawaited(
      server.forEach((HttpRequest request) async {
        try {
          if (request.method == 'GET' && request.uri.path == '/health') {
            final ready = await _isMapReady();
            request.response
              ..statusCode = HttpStatus.ok
              ..headers.contentType = ContentType.json
              ..write(jsonEncode(<String, Object>{'ready': ready}));
            await request.response.close();
            return;
          }

          if (request.method == 'POST' && request.uri.path == '/scene') {
            final body = await utf8.decoder.bind(request).join();
            final payload = body.trim().isEmpty
                ? <String, dynamic>{}
                : (jsonDecode(body) as Map<String, dynamic>);
            final scene = payload['scene']?.toString() ?? '';
            await _applyScene(scene);
            request.response
              ..statusCode = HttpStatus.ok
              ..headers.contentType = ContentType.json
              ..write(jsonEncode(<String, Object>{'ok': true, 'scene': scene}));
            await request.response.close();
            return;
          }

          request.response.statusCode = HttpStatus.notFound;
          await request.response.close();
        } catch (error) {
          request.response
            ..statusCode = HttpStatus.internalServerError
            ..headers.contentType = ContentType.json
            ..write(jsonEncode(<String, Object>{'error': '$error'}));
          await request.response.close();
        }
      }),
    );
  }

  T? _findWidget<T extends Widget>() {
    final root = WidgetsBinding.instance.rootElement;
    if (root == null) return null;
    T? match;
    void visitor(Element element) {
      if (match != null) return;
      final widget = element.widget;
      if (widget is T) {
        match = widget;
        return;
      }
      element.visitChildren(visitor);
    }

    root.visitChildren(visitor);
    return match;
  }

  Future<bool> _isMapReady() async {
    final filterBar = _findWidget<SpotFilterBar>();
    final materialSpinner = _findWidget<CircularProgressIndicator>();
    final cupertinoSpinner = _findWidget<CupertinoActivityIndicator>();
    final map = mapboxMap;
    if (filterBar == null ||
        materialSpinner != null ||
        cupertinoSpinner != null ||
        selectSpot == null ||
        selectSecureSpot == null ||
        map == null) {
      return false;
    }
    try {
      return await map.styleLayerExists('spots-singles') &&
          await map.styleLayerExists('secure-spots-singles');
    } catch (_) {
      return false;
    }
  }

  void _closeSheetIfOpen() {
    _findWidget<SpotDetailsSheet>()?.onClose();
    _findWidget<SecureSpotDetailsSheet>()?.onClose();
  }

  void _selectFilter(SpotFilter filter) {
    final filterBar = _findWidget<SpotFilterBar>();
    if (filterBar != null && filterBar.selectedFilter != filter) {
      filterBar.onFilterSelected(filter);
    }
  }

  Future<void> _waitForRenderedFeatures(
    mapbox.MapboxMap map, {
    required List<String> layerIds,
    Duration timeout = const Duration(seconds: 60),
  }) async {
    final deadline = DateTime.now().add(timeout);
    final queryBox = mapbox.RenderedQueryGeometry.fromScreenBox(
      mapbox.ScreenBox(
        min: mapbox.ScreenCoordinate(x: 0, y: 0),
        max: mapbox.ScreenCoordinate(x: 1400, y: 1400),
      ),
    );
    final queryOptions = mapbox.RenderedQueryOptions(layerIds: layerIds);
    var consecutiveMatches = 0;
    while (DateTime.now().isBefore(deadline)) {
      final features = await map.queryRenderedFeatures(queryBox, queryOptions);
      if (features.isNotEmpty) {
        consecutiveMatches++;
        if (consecutiveMatches >= 2) {
          await Future<void>.delayed(const Duration(milliseconds: 1200));
          return;
        }
      } else {
        consecutiveMatches = 0;
      }
      await Future<void>.delayed(const Duration(milliseconds: 750));
    }
    throw TimeoutException(
      'Timed out waiting for rendered GeoJSON features on layers $layerIds',
      timeout,
    );
  }

  Future<void> _waitForNoSpinners({
    Duration timeout = const Duration(seconds: 15),
  }) async {
    final deadline = DateTime.now().add(timeout);
    while (DateTime.now().isBefore(deadline)) {
      if (_findWidget<CircularProgressIndicator>() == null &&
          _findWidget<CupertinoActivityIndicator>() == null) {
        return;
      }
      await Future<void>.delayed(const Duration(milliseconds: 300));
    }
  }

  Future<void> _applyScene(String scene) async {
    final map = mapboxMap;
    if (map == null) {
      throw StateError('MapboxMap not ready yet');
    }
    switch (scene) {
      case '1_overview':
        _closeSheetIfOpen();
        _selectFilter(SpotFilter.all);
        await map.setCamera(
          mapbox.CameraOptions(
            center: mapbox.Point(coordinates: mapbox.Position(-74.0000, 40.7280)),
            zoom: 12.0,
          ),
        );
        await _waitForRenderedFeatures(
          map,
          layerIds: const <String>['spots-cluster', 'spots-singles'],
        );
        await _waitForNoSpinners();
        return;
      case '2_corral_sheet':
        _closeSheetIfOpen();
        _selectFilter(SpotFilter.all);
        await map.setCamera(
          mapbox.CameraOptions(
            center: mapbox.Point(coordinates: mapbox.Position(-74.0042, 40.7425)),
            zoom: 16.6,
          ),
        );
        await _waitForRenderedFeatures(
          map,
          layerIds: const <String>['spots-cluster', 'spots-singles'],
        );
        await _waitForNoSpinners();
        final corral = spotsById[_kCorralSiteId];
        if (corral == null) {
          throw StateError('Missing $_kCorralSiteId in assets/spots.geojson');
        }
        selectSpot?.call(corral);
        await Future<void>.delayed(const Duration(milliseconds: 1000));
        return;
      case '3_corrals_filter':
        _closeSheetIfOpen();
        _selectFilter(SpotFilter.corralsOnly);
        await map.setCamera(
          mapbox.CameraOptions(
            center: mapbox.Point(coordinates: mapbox.Position(-73.9960, 40.7320)),
            zoom: 13.4,
          ),
        );
        await Future<void>.delayed(const Duration(milliseconds: 2200));
        await _waitForRenderedFeatures(
          map,
          layerIds: const <String>['spots-cluster', 'spots-singles'],
        );
        await _waitForNoSpinners();
        return;
      case '4_dark_sheet':
        _closeSheetIfOpen();
        _selectFilter(SpotFilter.all);
        await Future<void>.delayed(const Duration(milliseconds: 1800));
        await map.setCamera(
          mapbox.CameraOptions(
            center: mapbox.Point(coordinates: mapbox.Position(-74.0022, 40.7395)),
            zoom: 16.6,
          ),
        );
        await _waitForRenderedFeatures(
          map,
          layerIds: const <String>['spots-cluster', 'spots-singles'],
        );
        await _waitForNoSpinners();
        final rack = spotsById[_kDarkRackSiteId];
        if (rack == null) {
          throw StateError('Missing $_kDarkRackSiteId in assets/spots.geojson');
        }
        selectSpot?.call(rack);
        await Future<void>.delayed(const Duration(milliseconds: 1000));
        return;
      case '5_sheltered_pod':
        _closeSheetIfOpen();
        _selectFilter(SpotFilter.shelteredOnly);
        await map.setCamera(
          mapbox.CameraOptions(
            center: mapbox.Point(coordinates: mapbox.Position(-73.9936, 40.7359)),
            zoom: 14.8,
          ),
        );
        await Future<void>.delayed(const Duration(milliseconds: 2200));
        await _waitForRenderedFeatures(
          map,
          layerIds: const <String>[
            'secure-spots-cluster',
            'secure-spots-singles',
          ],
        );
        await _waitForNoSpinners();
        final pod = targetPod;
        if (pod == null) {
          throw StateError(
            'Missing $_kOoneePodId in assets/secure_spots.geojson',
          );
        }
        selectSecureSpot?.call(pod);
        await Future<void>.delayed(const Duration(milliseconds: 1000));
        return;
      default:
        throw ArgumentError('Unknown scene: $scene');
    }
  }
}
