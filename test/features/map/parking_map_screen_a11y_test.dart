import 'dart:convert';
import 'dart:io';

import 'package:bikespotnyc/core/analytics/analytics_service.dart';
import 'package:bikespotnyc/core/data/secure_spots_repository.dart';
import 'package:bikespotnyc/core/data/spots_repository.dart';
import 'package:bikespotnyc/core/models/parking_spot.dart';
import 'package:bikespotnyc/core/models/rack_type.dart';
import 'package:bikespotnyc/core/models/secure_spot.dart';
import 'package:bikespotnyc/core/models/spot_filter.dart';
import 'package:bikespotnyc/features/map/parking_map_screen.dart';
import 'package:bikespotnyc/features/map/widgets/adaptive_fab.dart';
import 'package:bikespotnyc/features/map/widgets/map_zoom_controls.dart';
import 'package:bikespotnyc/features/map/widgets/spot_filter_bar.dart';
import 'package:bikespotnyc/features/search/widgets/map_search_bar.dart';
import 'package:bikespotnyc/features/secure_parking/widgets/secure_spot_details_sheet.dart';
import 'package:bikespotnyc/features/secure_parking/widgets/secure_tier_filter_bar.dart';
import 'package:bikespotnyc/features/spot_details/widgets/spot_details_sheet.dart';
import 'package:bikespotnyc/main.dart';
// ignore: deprecated_member_use
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart' as mapbox;
import 'package:shared_preferences/shared_preferences.dart';

class _RecordingAnalyticsSink implements AnalyticsSink {
  final List<(String, Map<String, Object>)> events =
      <(String, Map<String, Object>)>[];

  @override
  Future<void> logEvent(String name, Map<String, Object> parameters) async {
    events.add((name, Map<String, Object>.from(parameters)));
  }
}

class _FakeRemoteSpotsDataSource implements RemoteSpotsDataSource {
  @override
  Future<DateTime?> getRemoteUpdatedTimestamp() async => null;

  @override
  Future<void> downloadToFile(File destination) async {}
}

ByteData _sampleGeoJsonBytes() {
  const payload = '''
{
  "type": "FeatureCollection",
  "features": [
    {
      "type": "Feature",
      "geometry": {"type": "Point", "coordinates": [-74.004198, 40.742924]},
      "properties": {"site_id": "MN-1", "borough": "MN", "program": "Bike Corral", "racktype": "Bike Corral", "latitude": "40.742924", "longitude": "-74.004198"}
    },
    {
      "type": "Feature",
      "geometry": {"type": "Point", "coordinates": [-74.004197, 40.756616]},
      "properties": {"site_id": "MN-2", "borough": "MN", "program": "Bike Racks", "racktype": "Large Hoop", "latitude": "40.756616", "longitude": "-74.004197"}
    }
  ]
}
''';
  return ByteData.sublistView(Uint8List.fromList(utf8.encode(payload)));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempRoot;
  late Directory supportDir;
  late Directory docsDir;
  late _RecordingAnalyticsSink analyticsSink;
  late AnalyticsService analyticsService;
  late SpotsRepository spotsRepository;
  late SecureSpotsRepository secureSpotsRepository;

  setUp(() async {
    tempRoot = await Directory.systemTemp.createTemp('map_screen_a11y_test_');
    supportDir = Directory('${tempRoot.path}/support')..createSync();
    docsDir = Directory('${tempRoot.path}/docs')..createSync();
    SharedPreferences.setMockInitialValues(<String, Object>{});
    analyticsSink = _RecordingAnalyticsSink();
    analyticsService = AnalyticsService(sinks: <AnalyticsSink>[analyticsSink]);
    spotsRepository = SpotsRepository(
      supportDirProvider: () async => supportDir,
      documentsDirProvider: () async => docsDir,
      assetLoader: (_) async => _sampleGeoJsonBytes(),
      prefsProvider: SharedPreferences.getInstance,
      remoteDataSource: _FakeRemoteSpotsDataSource(),
      databaseDeleter: (_) async {},
    );
    secureSpotsRepository = SecureSpotsRepository(
      supportDirProvider: () async => supportDir,
      assetLoader: (_) async => ByteData.sublistView(
        Uint8List.fromList(
          utf8.encode('{"type":"FeatureCollection","features":[]}'),
        ),
      ),
      prefsProvider: SharedPreferences.getInstance,
      remoteDataSource: _FakeRemoteSpotsDataSource(),
    );
  });

  tearDown(() async {
    spotsRepository.dispose();
    secureSpotsRepository.dispose();
    if (await tempRoot.exists()) {
      await tempRoot.delete(recursive: true);
    }
  });

  Widget buildScreen({
    bool initialLoading = false,
    bool initialFilterLoading = false,
    Brightness brightness = Brightness.light,
    TextScaler textScaler = TextScaler.noScaling,
    EdgeInsets padding = EdgeInsets.zero,
    SpotFilter initialFilter = SpotFilter.all,
    ParkingSpot? initialSelectedSpot,
    SecureSpot? initialSelectedSecureSpot,
    void Function(ValueSetter<ParkingSpot>)? onSpotSelectorReady,
    void Function(ValueSetter<SecureSpot>)? onSecureSpotSelectorReady,
    List<NavigatorObserver> navigatorObservers = const <NavigatorObserver>[],
  }) {
    final screen = ParkingMapScreen(
      spotsRepository: spotsRepository,
      secureSpotsRepository: secureSpotsRepository,
      analyticsService: analyticsService,
      mapWidgetBuilder: (_) => const SizedBox.expand(),
      initialLoading: initialLoading,
      initialFilterLoading: initialFilterLoading,
      skipPlatformInit: true,
      initialFilter: initialFilter,
      initialSelectedSpot: initialSelectedSpot,
      initialSelectedSecureSpot: initialSelectedSecureSpot,
      onSpotSelectorReady: onSpotSelectorReady,
      onSecureSpotSelectorReady: onSecureSpotSelectorReady,
    );

    if (defaultTargetPlatform == TargetPlatform.iOS) {
      return CupertinoApp(
        theme: MyApp.buildCupertinoTheme(brightness),
        navigatorObservers: navigatorObservers,
        builder: (context, child) {
          final data = MediaQuery.of(
            context,
          ).copyWith(textScaler: textScaler, padding: padding);
          return MediaQuery(data: data, child: child!);
        },
        home: screen,
      );
    }

    return MaterialApp(
      theme: MyApp.buildMaterialTheme(brightness),
      navigatorObservers: navigatorObservers,
      builder: (context, child) {
        final data = MediaQuery.of(
          context,
        ).copyWith(textScaler: textScaler, padding: padding);
        return MediaQuery(data: data, child: child!);
      },
      home: screen,
    );
  }

  group('ParkingMapScreen accessibility & focus management', () {
    testWidgets(
      'blocks keyboard Tab focus and hides underlying controls from semantics while loading on Android and iOS',
      (WidgetTester tester) async {
        for (final platform in <TargetPlatform>[
          TargetPlatform.android,
          TargetPlatform.iOS,
        ]) {
          final semanticsHandle = tester.ensureSemantics();
          debugDefaultTargetPlatformOverride = platform;
          try {
            await tester.pumpWidget(buildScreen(initialLoading: true));
            await tester.pump();

            expect(
              find.bySemanticsLabel('Loading bicycle parking spots'),
              findsOneWidget,
            );
            expect(
              find.bySemanticsLabel('All bike parking spots'),
              findsNothing,
            );
            expect(find.bySemanticsLabel('Zoom in'), findsNothing);
            expect(
              find.bySemanticsLabel('Center map on my location'),
              findsNothing,
            );

            await tester.sendKeyEvent(LogicalKeyboardKey.tab);
            await tester.pump();
            final focused = FocusManager.instance.primaryFocus;
            final focusedContext = focused?.context;
            final insideFilterBar =
                focusedContext != null &&
                focusedContext.findAncestorWidgetOfExactType<SpotFilterBar>() !=
                    null;
            final insideZoom =
                focusedContext != null &&
                focusedContext
                        .findAncestorWidgetOfExactType<MapZoomControls>() !=
                    null;
            final insideFab =
                focusedContext != null &&
                focusedContext.findAncestorWidgetOfExactType<AdaptiveFab>() !=
                    null;
            expect(insideFilterBar, isFalse);
            expect(insideZoom, isFalse);
            expect(insideFab, isFalse);
          } finally {
            debugDefaultTargetPlatformOverride = null;
            semanticsHandle.dispose();
          }
        }
      },
    );

    testWidgets(
      'traverses MapSearchBar -> SavedSpotsPillButton -> SpotFilterBar -> MapZoomControls -> AdaptiveFab via Tab and activates controls via Enter/Space on Android',
      (WidgetTester tester) async {
        final semanticsHandle = tester.ensureSemantics();
        debugDefaultTargetPlatformOverride = TargetPlatform.android;
        try {
          await tester.pumpWidget(buildScreen(initialLoading: false));
          await tester.pumpAndSettle();

          expect(
            find.bySemanticsLabel('Interactive NYC bicycle parking map'),
            findsOneWidget,
          );

          final visitedLabels = <String>[];
          for (var i = 0; i < 10; i++) {
            await tester.sendKeyEvent(LogicalKeyboardKey.tab);
            await tester.pump();
            final focusedContext = FocusManager.instance.primaryFocus?.context;
            expect(focusedContext, isNotNull);

            if (focusedContext!
                    .findAncestorWidgetOfExactType<MapSearchBar>() !=
                null) {
              visitedLabels.add('search:$i');
            } else if (focusedContext
                    .findAncestorWidgetOfExactType<SavedSpotsPillButton>() !=
                null) {
              visitedLabels.add('saved:$i');
            } else if (focusedContext
                    .findAncestorWidgetOfExactType<SpotFilterBar>() !=
                null) {
              final textWidget = focusedContext
                  .findAncestorWidgetOfExactType<MergeSemantics>()
                  ?.child;
              expect(textWidget, isNotNull);
              visitedLabels.add('filter:$i');
              if (i == 5) {
                // Activate fourth pill ("Bike Corrals") via Space key.
                await tester.sendKeyEvent(LogicalKeyboardKey.space);
                await tester.pumpAndSettle();
              }
            } else if (focusedContext
                    .findAncestorWidgetOfExactType<MapZoomControls>() !=
                null) {
              visitedLabels.add('zoom:$i');
            } else if (focusedContext
                    .findAncestorWidgetOfExactType<AdaptiveFab>() !=
                null) {
              visitedLabels.add('fab:$i');
              // Activate AdaptiveFab via Enter key to verify status banner.
              await tester.sendKeyEvent(LogicalKeyboardKey.enter);
              await tester.pump();
            }
          }

          expect(visitedLabels, <String>[
            'search:0',
            'saved:1',
            'filter:2',
            'filter:3',
            'filter:4',
            'filter:5',
            'filter:6',
            'zoom:7',
            'zoom:8',
            'fab:9',
          ]);

          expect(analyticsSink.events, hasLength(1));
          expect(analyticsSink.events.single.$1, 'map_filter_changed');
          expect(analyticsSink.events.single.$2, <String, Object>{
            'filter': 'corrals',
          });

          // Live-region status banner appeared when centering without location.
          expect(
            find.text(
              'Current location is not available yet. Try again shortly.',
            ),
            findsOneWidget,
          );
          await tester.tap(find.bySemanticsLabel('Dismiss status message'));
          await tester.pumpAndSettle();
          expect(
            find.text(
              'Current location is not available yet. Try again shortly.',
            ),
            findsNothing,
          );
        } finally {
          debugDefaultTargetPlatformOverride = null;
          semanticsHandle.dispose();
        }
      },
    );

    testWidgets(
      'traverses MapSearchBar -> SavedSpotsPillButton -> SpotFilterBar -> MapZoomControls -> AdaptiveFab via Tab and activates via Space/Enter on iOS',
      (WidgetTester tester) async {
        final semanticsHandle = tester.ensureSemantics();
        debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
        try {
          await tester.pumpWidget(buildScreen(initialLoading: false));
          await tester.pumpAndSettle();

          final visitedGroups = <String>[];
          for (var i = 0; i < 10; i++) {
            await tester.sendKeyEvent(LogicalKeyboardKey.tab);
            await tester.pump();
            final focusedContext = FocusManager.instance.primaryFocus?.context;
            expect(focusedContext, isNotNull);

            if (focusedContext!
                    .findAncestorWidgetOfExactType<MapSearchBar>() !=
                null) {
              visitedGroups.add('search');
            } else if (focusedContext
                    .findAncestorWidgetOfExactType<SavedSpotsPillButton>() !=
                null) {
              visitedGroups.add('saved');
            } else if (focusedContext
                    .findAncestorWidgetOfExactType<SpotFilterBar>() !=
                null) {
              visitedGroups.add('filter');
              if (i == 5) {
                await tester.sendKeyEvent(LogicalKeyboardKey.enter);
                await tester.pumpAndSettle();
              }
            } else if (focusedContext
                    .findAncestorWidgetOfExactType<MapZoomControls>() !=
                null) {
              visitedGroups.add('zoom');
            } else if (focusedContext
                    .findAncestorWidgetOfExactType<AdaptiveFab>() !=
                null) {
              visitedGroups.add('fab');
              await tester.sendKeyEvent(LogicalKeyboardKey.space);
              await tester.pump();
            }
          }

          expect(visitedGroups, <String>[
            'search',
            'saved',
            'filter',
            'filter',
            'filter',
            'filter',
            'filter',
            'zoom',
            'zoom',
            'fab',
          ]);
          expect(analyticsSink.events, hasLength(1));
          expect(analyticsSink.events.single.$1, 'map_filter_changed');
          expect(analyticsSink.events.single.$2, <String, Object>{
            'filter': 'corrals',
          });
          expect(
            find.text(
              'Current location is not available yet. Try again shortly.',
            ),
            findsOneWidget,
          );

          await tester.tap(find.bySemanticsLabel('Dismiss status message'));
          await tester.pumpAndSettle();
        } finally {
          debugDefaultTargetPlatformOverride = null;
          semanticsHandle.dispose();
        }
      },
    );

    testWidgets(
      'renders all controls without overflow or collision in portrait 320x480 and landscape 480x320 at 2.0x text scaling',
      (WidgetTester tester) async {
        final configs =
            <(TargetPlatform, Size, EdgeInsets, AccessibilityGuideline)>[
              (
                TargetPlatform.android,
                const Size(320, 480),
                const EdgeInsets.only(top: 24),
                androidTapTargetGuideline,
              ),
              (
                TargetPlatform.android,
                const Size(480, 320),
                const EdgeInsets.only(left: 24, right: 24),
                androidTapTargetGuideline,
              ),
              (
                TargetPlatform.iOS,
                const Size(320, 480),
                const EdgeInsets.only(top: 59, bottom: 34),
                iOSTapTargetGuideline,
              ),
              (
                TargetPlatform.iOS,
                const Size(480, 320),
                const EdgeInsets.only(left: 44, right: 44, bottom: 21),
                iOSTapTargetGuideline,
              ),
            ];

        for (final (platform, size, padding, tapGuideline) in configs) {
          final semanticsHandle = tester.ensureSemantics();
          debugDefaultTargetPlatformOverride = platform;
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;
          try {
            await tester.pumpWidget(
              buildScreen(
                initialLoading: false,
                brightness: Brightness.dark,
                textScaler: const TextScaler.linear(2.0),
                padding: padding,
              ),
            );
            await tester.pumpAndSettle();

            expect(tester.takeException(), isNull);

            final filterRect = tester.getRect(find.byType(SpotFilterBar));
            final zoomRect = tester.getRect(find.byType(MapZoomControls));
            final fabRect = tester.getRect(find.byType(AdaptiveFab));

            // Filter bar clears top inset; right-hand zoom controls & FAB stay below filter bar and do not overlap.
            expect(filterRect.top, greaterThanOrEqualTo(padding.top));
            expect(filterRect.overlaps(zoomRect), isFalse);
            expect(filterRect.overlaps(fabRect), isFalse);
            expect(zoomRect.overlaps(fabRect), isFalse);
            expect(zoomRect.left, greaterThanOrEqualTo(padding.left));
            expect(zoomRect.bottom, lessThanOrEqualTo(fabRect.top));

            await expectLater(tester, meetsGuideline(tapGuideline));
            await expectLater(
              tester,
              meetsGuideline(labeledTapTargetGuideline),
            );
            await expectLater(tester, meetsGuideline(textContrastGuideline));
          } finally {
            tester.view.reset();
            debugDefaultTargetPlatformOverride = null;
            semanticsHandle.dispose();
          }
        }
      },
    );

    test(
      'styleUriForBrightness selects Mapbox Streets in light mode and Mapbox Dark in dark mode',
      () {
        expect(
          ParkingMapScreen.styleUriForBrightness(Brightness.light),
          mapbox.MapboxStyles.MAPBOX_STREETS,
        );
        expect(
          ParkingMapScreen.styleUriForBrightness(Brightness.dark),
          mapbox.MapboxStyles.DARK,
        );
      },
    );

    testWidgets(
      'selecting spots opens and switches SpotDetailsSheet inline without PopupRoutes and dismisses via Escape or Close',
      (WidgetTester tester) async {
        final semanticsHandle = tester.ensureSemantics();
        debugDefaultTargetPlatformOverride = TargetPlatform.android;
        try {
          final pushedRoutes = <Route<dynamic>>[];
          final routeRecorder = _RecordingNavigatorObserver(pushedRoutes);
          late ValueSetter<ParkingSpot> selectSpot;

          await tester.pumpWidget(
            buildScreen(
              initialLoading: false,
              onSpotSelectorReady: (fn) => selectSpot = fn,
              navigatorObservers: <NavigatorObserver>[routeRecorder],
            ),
          );
          await tester.pumpAndSettle();

          expect(find.byType(SpotDetailsSheet), findsNothing);

          const spotA = ParkingSpot(
            borough: 'MN',
            boroughName: 'Manhattan',
            siteId: 'S.0032922',
            rackType: RackType.bikeCorral,
            latitude: 40.742924,
            longitude: -74.004198,
            ifoAddress: '400 W 17 Street',
            program: 'Bike Corral',
          );
          const spotB = ParkingSpot(
            borough: 'BK',
            boroughName: 'Brooklyn',
            siteId: 'S.0007416',
            rackType: RackType.uRack,
            latitude: 40.676873,
            longitude: -73.980247,
            ifoAddress: '194 5 AV',
          );

          selectSpot(spotA);
          await tester.pumpAndSettle();

          expect(find.byType(SpotDetailsSheet), findsOneWidget);
          expect(find.text('400 W 17 Street'), findsOneWidget);
          expect(pushedRoutes.whereType<PopupRoute<dynamic>>(), isEmpty);
          expect(
            analyticsSink.events.where((e) => e.$1 == 'parking_details'),
            hasLength(1),
          );

          // Switching directly to Spot B updates sheet in-place and logs a 2nd view.
          selectSpot(spotB);
          await tester.pumpAndSettle();

          expect(find.byType(SpotDetailsSheet), findsOneWidget);
          expect(find.text('194 5 Ave'), findsOneWidget);
          expect(find.text('400 W 17 Street'), findsNothing);
          expect(
            analyticsSink.events.where((e) => e.$1 == 'parking_details'),
            hasLength(2),
          );

          // Escape key dismisses the inline sheet.
          await tester.sendKeyEvent(LogicalKeyboardKey.escape);
          await tester.pumpAndSettle();
          expect(find.byType(SpotDetailsSheet), findsNothing);

          // Re-select and dismiss via Close button.
          selectSpot(spotA);
          await tester.pumpAndSettle();
          expect(find.byType(SpotDetailsSheet), findsOneWidget);
          await tester.tap(find.bySemanticsLabel('Close spot details'));
          await tester.pumpAndSettle();
          expect(find.byType(SpotDetailsSheet), findsNothing);
        } finally {
          debugDefaultTargetPlatformOverride = null;
          semanticsHandle.dispose();
        }
      },
    );

    testWidgets(
      'renders SpotDetailsSheet and MapStatusBanner without overflow or overlap at 2.0x text scale on 320x480 and 480x320',
      (WidgetTester tester) async {
        const testSpot = ParkingSpot(
          borough: 'MN',
          boroughName: 'Manhattan',
          siteId: 'S.0032922',
          rackType: RackType.bikeCorral,
          latitude: 40.742924,
          longitude: -74.004198,
          ifoAddress: '400 W 17 Street',
          fromStreet: '9 Avenue',
          toStreet: '10 Avenue',
          sideOfStreet: 'S',
          neighborhood: 'Chelsea-Hudson Yards',
          program: 'Bike Corral',
        );

        final configs = <(TargetPlatform, Size, EdgeInsets)>[
          (
            TargetPlatform.android,
            const Size(320, 480),
            const EdgeInsets.only(top: 24),
          ),
          (
            TargetPlatform.android,
            const Size(480, 320),
            const EdgeInsets.only(left: 24, right: 24),
          ),
          (
            TargetPlatform.iOS,
            const Size(320, 480),
            const EdgeInsets.only(top: 59, bottom: 34),
          ),
          (
            TargetPlatform.iOS,
            const Size(480, 320),
            const EdgeInsets.only(left: 44, right: 44, bottom: 21),
          ),
        ];

        for (final (platform, size, padding) in configs) {
          final semanticsHandle = tester.ensureSemantics();
          debugDefaultTargetPlatformOverride = platform;
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;
          try {
            late ValueSetter<ParkingSpot> selectSpot;
            await tester.pumpWidget(const SizedBox.shrink());
            await tester.pumpWidget(
              buildScreen(
                initialLoading: false,
                brightness: Brightness.light,
                textScaler: const TextScaler.linear(2.0),
                padding: padding,
                onSpotSelectorReady: (fn) => selectSpot = fn,
              ),
            );
            await tester.pumpAndSettle();

            // Trigger status banner via AdaptiveFab when location is absent, then select a spot.
            await tester.tap(find.byType(AdaptiveFab));
            await tester.pumpAndSettle();
            selectSpot(testSpot);
            await tester.pumpAndSettle();

            expect(tester.takeException(), isNull);
            final filterRect = tester.getRect(find.byType(SpotFilterBar));
            final sheetRect = tester.getRect(find.byType(SpotDetailsSheet));
            expect(filterRect.overlaps(sheetRect), isFalse);
            if (size.width > size.height) {
              final zoomRect = tester.getRect(find.byType(MapZoomControls));
              final fabRect = tester.getRect(find.byType(AdaptiveFab));
              expect(sheetRect.overlaps(zoomRect), isFalse);
              expect(sheetRect.overlaps(fabRect), isFalse);
            }
          } finally {
            tester.view.reset();
            debugDefaultTargetPlatformOverride = null;
            semanticsHandle.dispose();
          }
        }
      },
    );

    testWidgets(
      'Sheltered filter shows SecureTierFilterBar with Pods/Shelters, Garages hides it, and SecureSpotDetailsSheet opens inline without overlap at 2.0x text scale',
      (WidgetTester tester) async {
        const secureSpot = SecureSpot(
          secureId: 'oonee-atlantic-terminal',
          name: 'Oonee Pod — Atlantic Terminal',
          operator: 'Oonee',
          securityTier: SecurityTier.enclosedPod,
          latitude: 40.6844,
          longitude: -73.9776,
          address: '625 Atlantic Ave, Brooklyn, NY 11217',
          borough: 'Brooklyn',
          capacity: 20,
          ebikeAllowed: true,
          bookingUrl: 'https://www.oonee.us',
        );

        final semanticsHandle = tester.ensureSemantics();
        debugDefaultTargetPlatformOverride = TargetPlatform.android;
        tester.view.physicalSize = const Size(320, 480);
        tester.view.devicePixelRatio = 1.0;
        try {
          final pushedRoutes = <Route<dynamic>>[];
          final observer = _RecordingNavigatorObserver(pushedRoutes);
          late ValueSetter<SecureSpot> selectSecureSpot;

          await tester.pumpWidget(
            buildScreen(
              initialLoading: false,
              textScaler: const TextScaler.linear(2.0),
              onSecureSpotSelectorReady: (fn) => selectSecureSpot = fn,
              navigatorObservers: <NavigatorObserver>[observer],
            ),
          );
          await tester.pumpAndSettle();

          expect(find.byType(SecureTierFilterBar), findsNothing);
          await tester.ensureVisible(find.text('Sheltered'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Sheltered'));
          await tester.pumpAndSettle();

          expect(find.byType(SecureTierFilterBar), findsOneWidget);
          expect(find.text('All Sheltered'), findsOneWidget);
          expect(find.text('Pods'), findsOneWidget);
          expect(find.text('Shelters'), findsOneWidget);
          expect(
            find.descendant(
              of: find.byType(SecureTierFilterBar),
              matching: find.text('Garages'),
            ),
            findsNothing,
          );
          expect(
            analyticsSink.events.where((e) => e.$1 == 'secure_layer_toggled'),
            hasLength(1),
          );
          expect(
            analyticsSink.events
                .firstWhere((e) => e.$1 == 'secure_layer_toggled')
                .$2,
            <String, Object>{'enabled': 'true', 'tier_filter': 'sheltered'},
          );

          selectSecureSpot(secureSpot);
          await tester.pumpAndSettle();
          expect(find.byType(SecureSpotDetailsSheet), findsOneWidget);
          expect(pushedRoutes.whereType<PopupRoute<dynamic>>(), isEmpty);
          expect(tester.takeException(), isNull);

          final tierRect = tester.getRect(find.byType(SecureTierFilterBar));
          final sheetRect = tester.getRect(find.byType(SecureSpotDetailsSheet));
          expect(tierRect.overlaps(sheetRect), isFalse);

          await tester.ensureVisible(find.text('Garages'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Garages'));
          await tester.pumpAndSettle();
          expect(find.byType(SecureTierFilterBar), findsNothing);
          expect(
            analyticsSink.events
                .lastWhere((e) => e.$1 == 'map_filter_changed')
                .$2,
            <String, Object>{'filter': 'garages'},
          );
          expect(
            analyticsSink.events
                .lastWhere((e) => e.$1 == 'secure_layer_toggled')
                .$2,
            <String, Object>{
              'enabled': 'true',
              'tier_filter': 'staffed_garage',
            },
          );

          await tester.sendKeyEvent(LogicalKeyboardKey.escape);
          await tester.pumpAndSettle();
          expect(find.byType(SecureSpotDetailsSheet), findsNothing);
        } finally {
          tester.view.reset();
          debugDefaultTargetPlatformOverride = null;
          semanticsHandle.dispose();
        }
      },
    );

    testWidgets(
      'renders non-blocking filter loading pill without overflow or overlap at 2.0x text scale on Android and iOS',
      (WidgetTester tester) async {
        final configs = <(TargetPlatform, Size, EdgeInsets)>[
          (
            TargetPlatform.android,
            const Size(320, 480),
            const EdgeInsets.only(top: 24),
          ),
          (
            TargetPlatform.android,
            const Size(480, 320),
            const EdgeInsets.only(left: 24, right: 24),
          ),
          (
            TargetPlatform.iOS,
            const Size(320, 480),
            const EdgeInsets.only(top: 59, bottom: 34),
          ),
          (
            TargetPlatform.iOS,
            const Size(480, 320),
            const EdgeInsets.only(left: 44, right: 44, bottom: 21),
          ),
        ];

        for (final (platform, size, padding) in configs) {
          final semanticsHandle = tester.ensureSemantics();
          debugDefaultTargetPlatformOverride = platform;
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;
          try {
            await tester.pumpWidget(const SizedBox.shrink());
            await tester.pumpWidget(
              buildScreen(
                initialLoading: false,
                initialFilterLoading: true,
                initialFilter: SpotFilter.sidewalkRacksOnly,
                textScaler: const TextScaler.linear(2.0),
                padding: padding,
              ),
            );
            await tester.pump();

            expect(tester.takeException(), isNull);
            final pillFinder = find.byKey(
              const ValueKey('mapFilterLoadingPill'),
            );
            expect(pillFinder, findsOneWidget);
            expect(find.text('Updating spots…'), findsOneWidget);

            final pillRect = tester.getRect(pillFinder);
            final zoomRect = tester.getRect(find.byType(MapZoomControls));
            final fabRect = tester.getRect(find.byType(AdaptiveFab));
            expect(pillRect.overlaps(zoomRect), isFalse);
            expect(pillRect.overlaps(fabRect), isFalse);

            await expectLater(tester, meetsGuideline(textContrastGuideline));
          } finally {
            tester.view.reset();
            debugDefaultTargetPlatformOverride = null;
            semanticsHandle.dispose();
          }
        }
      },
    );
  });
}

class _RecordingNavigatorObserver extends NavigatorObserver {
  final List<Route<dynamic>> pushedRoutes;

  _RecordingNavigatorObserver(this.pushedRoutes);

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    pushedRoutes.add(route);
  }
}
