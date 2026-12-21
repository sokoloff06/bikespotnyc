import 'dart:convert';
import 'dart:io';

import 'package:bikespotnyc/core/analytics/analytics_service.dart';
import 'package:bikespotnyc/core/data/spots_repository.dart';
import 'package:bikespotnyc/features/search/destination_search_service.dart';
import 'package:bikespotnyc/features/search/shared_destination_parser.dart';
import 'package:bikespotnyc/features/search/widgets/destination_search_sheet.dart';
import 'package:bikespotnyc/main.dart';
// ignore: deprecated_member_use
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeRemoteSpotsDataSource implements RemoteSpotsDataSource {
  @override
  Future<DateTime?> getRemoteUpdatedTimestamp() async => null;

  @override
  Future<void> downloadToFile(File destination) async {}
}

class _RecordingAnalyticsSink implements AnalyticsSink {
  final List<(String, Map<String, Object>)> events =
      <(String, Map<String, Object>)>[];

  @override
  Future<void> logEvent(String name, Map<String, Object> parameters) async {
    events.add((name, Map<String, Object>.from(parameters)));
  }
}

ByteData _sampleGeoJsonBytes() {
  const payload = '''
{
  "type": "FeatureCollection",
  "features": [
    {
      "type": "Feature",
      "geometry": {"type": "Point", "coordinates": [-74.004198, 40.742924]},
      "properties": {"site_id": "S.0032922", "borough": "MN", "boroname": "Manhattan", "ntaname": "Chelsea-Hudson Yards", "ifoaddress": "400 W 17 Street", "onstreet": "W 17 Street", "program": "Bike Corral", "racktype": "Bike Corral"}
    }
  ]
}
''';
  return ByteData.sublistView(Uint8List.fromList(utf8.encode(payload)));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('SharedDestinationParser', () {
    test('parses Google Maps URL with @lat,lng and place name', () {
      final parsed = SharedDestinationParser.parse(
        'https://www.google.com/maps/place/Russ+%26+Daughters/@40.7222,-73.9881,17z',
      );
      expect(parsed, isNotNull);
      expect(parsed!.hasCoordinates, isTrue);
      expect(parsed.label, 'Russ & Daughters');
      expect(parsed.latitude, closeTo(40.7222, 1e-4));
      expect(parsed.longitude, closeTo(-73.9881, 1e-4));
    });

    test('parses Apple Maps ll URL, geo URI, and raw coordinates', () {
      final apple = SharedDestinationParser.parse(
        'https://maps.apple.com/?ll=40.7580,-73.9855&q=Times+Square',
      );
      expect(apple!.latitude, closeTo(40.7580, 1e-4));
      expect(apple.label, 'Times Square');

      final geo = SharedDestinationParser.parse(
        'geo:0,0?q=40.7429,-74.0042(Chelsea+Corral)',
      );
      expect(geo!.latitude, closeTo(40.7429, 1e-4));
      expect(geo.label, 'Chelsea Corral');

      final raw = SharedDestinationParser.parse('40.6844, -73.9776');
      expect(raw!.hasCoordinates, isTrue);
      expect(raw.longitude, closeTo(-73.9776, 1e-4));
    });

    test('strips shortlink URLs from multi-line shared venue messages', () {
      final parsed = SharedDestinationParser.parse(
        'Russ & Daughters\n179 E Houston St, New York, NY 10002\nhttps://maps.app.goo.gl/abc123',
      );
      expect(parsed!.hasCoordinates, isFalse);
      expect(
        parsed.query,
        'Russ & Daughters, 179 E Houston St, New York, NY 10002',
      );
    });
  });

  group('DestinationSearchService & DestinationSearchSheet', () {
    late Directory tempRoot;
    late SpotsRepository spotsRepository;

    setUp(() async {
      tempRoot = await Directory.systemTemp.createTemp('dest_search_test_');
      SharedPreferences.setMockInitialValues(<String, Object>{});
      spotsRepository = SpotsRepository(
        supportDirProvider: () async => tempRoot,
        documentsDirProvider: () async => tempRoot,
        assetLoader: (_) async => _sampleGeoJsonBytes(),
        prefsProvider: SharedPreferences.getInstance,
        remoteDataSource: _FakeRemoteSpotsDataSource(),
        databaseDeleter: (_) async {},
      );
    });

    tearDown(() async {
      spotsRepository.dispose();
      if (await tempRoot.exists()) {
        await tempRoot.delete(recursive: true);
      }
    });

    test('queries Mapbox Geocoding bounded to NYC and falls back offline on failure', () async {
      Uri? capturedUri;
      final onlineClient = MockClient((request) async {
        capturedUri = request.url;
        return http.Response(
          jsonEncode(<String, dynamic>{
            'features': <Map<String, dynamic>>[
              <String, dynamic>{
                'text': 'Chelsea Market',
                'place_name': 'Chelsea Market, 75 9th Ave, New York, NY',
                'center': <double>[-74.0060, 40.7424],
              },
            ],
          }),
          200,
        );
      });

      final service = DestinationSearchService(
        spotsRepository: spotsRepository,
        mapboxAccessToken: 'pk.test_token',
        httpClient: onlineClient,
        prefsProvider: SharedPreferences.getInstance,
      );

      final results = await service.search('Chelsea');
      expect(capturedUri!.queryParameters['bbox'], DestinationSearchService.nycBbox);
      expect(results, hasLength(1));
      expect(results.single.title, 'Chelsea Market');
      expect(results.single.resultType, 'mapbox');

      // Offline fallback uses local spots.geojson index.
      final offlineService = DestinationSearchService(
        spotsRepository: spotsRepository,
        mapboxAccessToken: 'pk.test_token',
        httpClient: MockClient((_) async => http.Response('err', 503)),
        prefsProvider: SharedPreferences.getInstance,
      );
      final offlineResults = await offlineService.search('Chelsea');
      expect(offlineResults, isNotEmpty);
      expect(offlineResults.first.resultType, 'offline_local');
    });

    test('persists at most 5 recent destinations and supports clear', () async {
      final service = DestinationSearchService(
        spotsRepository: spotsRepository,
        mapboxAccessToken: '',
        prefsProvider: SharedPreferences.getInstance,
      );

      for (var i = 0; i < 7; i++) {
        await service.addRecentDestination(
          DestinationResult(
            title: 'Place $i',
            subtitle: 'NYC',
            latitude: 40.7 + i * 0.01,
            longitude: -74.0,
            resultType: 'mapbox',
          ),
        );
      }
      final recents = await service.getRecentDestinations();
      expect(recents, hasLength(5));
      expect(recents.first.title, 'Place 6');

      await service.clearRecentDestinations();
      expect(await service.getRecentDestinations(), isEmpty);
    });

    testWidgets(
      'Paste action resolves coordinates directly and sheet meets WCAG guidelines on Android & iOS',
      (WidgetTester tester) async {
        final sink = _RecordingAnalyticsSink();
        final analytics = AnalyticsService(sinks: <AnalyticsSink>[sink]);
        final service = DestinationSearchService(
          spotsRepository: spotsRepository,
          mapboxAccessToken: '',
          prefsProvider: SharedPreferences.getInstance,
        );

        for (final (platform, brightness, tapGuideline)
            in <(TargetPlatform, Brightness, AccessibilityGuideline)>[
              (
                TargetPlatform.android,
                Brightness.light,
                androidTapTargetGuideline,
              ),
              (TargetPlatform.iOS, Brightness.dark, iOSTapTargetGuideline),
            ]) {
          final semanticsHandle = tester.ensureSemantics();
          debugDefaultTargetPlatformOverride = platform;
          try {
            DestinationResult? selected;
            final sheet = DestinationSearchSheet(
              searchService: service,
              analytics: analytics,
              clipboardReader: () async =>
                  'https://maps.apple.com/?ll=40.7429,-74.0042&q=Chelsea+Corral',
              onDestinationSelected: (d) => selected = d,
            );

            await tester.pumpWidget(
              platform == TargetPlatform.iOS
                  ? CupertinoApp(
                      theme: MyApp.buildCupertinoTheme(brightness),
                      home: CupertinoPageScaffold(child: sheet),
                    )
                  : MaterialApp(
                      theme: MyApp.buildMaterialTheme(brightness),
                      home: Scaffold(body: sheet),
                    ),
            );
            await tester.pumpAndSettle();

            await expectLater(tester, meetsGuideline(tapGuideline));
            await expectLater(
              tester,
              meetsGuideline(labeledTapTargetGuideline),
            );
            await expectLater(tester, meetsGuideline(textContrastGuideline));

            await tester.tap(
              find.bySemanticsLabel('Paste address or map link from clipboard'),
            );
            await tester.pumpAndSettle();

            expect(selected, isNotNull);
            expect(selected!.title, 'Chelsea Corral');
            expect(
              sink.events.any((e) => e.$1 == 'destination_searched'),
              isTrue,
            );
          } finally {
            debugDefaultTargetPlatformOverride = null;
            semanticsHandle.dispose();
          }
        }
      },
    );
  });
}
