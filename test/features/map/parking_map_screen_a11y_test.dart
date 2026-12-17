import 'dart:convert';
import 'dart:io';

import 'package:bikespotnyc/core/analytics/analytics_service.dart';
import 'package:bikespotnyc/core/data/spots_repository.dart';
import 'package:bikespotnyc/features/map/parking_map_screen.dart';
import 'package:bikespotnyc/features/map/widgets/adaptive_fab.dart';
import 'package:bikespotnyc/features/map/widgets/map_zoom_controls.dart';
import 'package:bikespotnyc/features/map/widgets/spot_filter_bar.dart';
import 'package:bikespotnyc/main.dart';
// ignore: deprecated_member_use
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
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
  });

  tearDown(() async {
    spotsRepository.dispose();
    if (await tempRoot.exists()) {
      await tempRoot.delete(recursive: true);
    }
  });

  Widget buildScreen({
    bool initialLoading = false,
    Brightness brightness = Brightness.light,
    TextScaler textScaler = TextScaler.noScaling,
    EdgeInsets padding = EdgeInsets.zero,
  }) {
    final screen = ParkingMapScreen(
      spotsRepository: spotsRepository,
      analyticsService: analyticsService,
      mapWidgetBuilder: (_) => const SizedBox.expand(),
      initialLoading: initialLoading,
      skipPlatformInit: true,
    );

    if (defaultTargetPlatform == TargetPlatform.iOS) {
      return CupertinoApp(
        theme: MyApp.buildCupertinoTheme(brightness),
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
      'traverses SpotFilterBar -> MapZoomControls -> AdaptiveFab via Tab and activates controls via Enter/Space on Android',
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
          for (var i = 0; i < 6; i++) {
            await tester.sendKeyEvent(LogicalKeyboardKey.tab);
            await tester.pump();
            final focusedContext = FocusManager.instance.primaryFocus?.context;
            expect(focusedContext, isNotNull);

            if (focusedContext!
                    .findAncestorWidgetOfExactType<SpotFilterBar>() !=
                null) {
              final textWidget = focusedContext
                  .findAncestorWidgetOfExactType<MergeSemantics>()
                  ?.child;
              expect(textWidget, isNotNull);
              visitedLabels.add('filter:$i');
              if (i == 1) {
                // Activate second pill ("Bike Corrals") via Space key.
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
            'filter:0',
            'filter:1',
            'filter:2',
            'zoom:3',
            'zoom:4',
            'fab:5',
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
      'traverses SpotFilterBar -> MapZoomControls -> AdaptiveFab via Tab and activates via Space/Enter on iOS',
      (WidgetTester tester) async {
        final semanticsHandle = tester.ensureSemantics();
        debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
        try {
          await tester.pumpWidget(buildScreen(initialLoading: false));
          await tester.pumpAndSettle();

          final visitedGroups = <String>[];
          for (var i = 0; i < 6; i++) {
            await tester.sendKeyEvent(LogicalKeyboardKey.tab);
            await tester.pump();
            final focusedContext = FocusManager.instance.primaryFocus?.context;
            expect(focusedContext, isNotNull);

            if (focusedContext!
                    .findAncestorWidgetOfExactType<SpotFilterBar>() !=
                null) {
              visitedGroups.add('filter');
              if (i == 1) {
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

            // Filter bar clears top inset; zoom controls & FAB sit below filter bar and do not overlap.
            expect(filterRect.top, greaterThanOrEqualTo(padding.top));
            expect(filterRect.overlaps(zoomRect), isFalse);
            expect(filterRect.overlaps(fabRect), isFalse);
            expect(zoomRect.overlaps(fabRect), isFalse);
            expect(zoomRect.left, greaterThanOrEqualTo(padding.left));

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
  });
}
