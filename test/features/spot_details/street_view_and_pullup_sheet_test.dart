import 'package:bikespotnyc/core/analytics/analytics_service.dart';
import 'package:bikespotnyc/core/models/parking_spot.dart';
import 'package:bikespotnyc/core/models/rack_type.dart';
import 'package:bikespotnyc/features/spot_details/street_view_launcher.dart';
import 'package:bikespotnyc/features/spot_details/widgets/spot_details_sheet.dart';
import 'package:bikespotnyc/main.dart';
// ignore: deprecated_member_use
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:url_launcher/url_launcher.dart';

class _RecordingAnalyticsSink implements AnalyticsSink {
  final List<(String, Map<String, Object>)> events =
      <(String, Map<String, Object>)>[];

  @override
  Future<void> logEvent(String name, Map<String, Object> parameters) async {
    events.add((name, Map<String, Object>.from(parameters)));
  }
}

void main() {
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
    dateInstalled: '2022/12/20',
  );

  group('StreetViewLauncher', () {
    test('builds platform-specific candidate URIs', () {
      final androidUris = StreetViewLauncher.candidateUris(
        testSpot,
        isIOS: false,
      );
      expect(
        androidUris.first.toString(),
        'google.streetview:cbll=40.742924,-74.004198',
      );
      expect(
        androidUris.last.toString(),
        contains('https://www.google.com/maps/@?api=1&map_action=pano'),
      );

      final iosUris = StreetViewLauncher.candidateUris(testSpot, isIOS: true);
      expect(
        iosUris.first.toString(),
        'comgooglemaps://?center=40.742924,-74.004198&mapmode=streetview',
      );
      expect(iosUris.last.toString(), contains('map_action=pano'));
    });

    testWidgets('falls back to web Street View and logs street_view_opened once', (
      WidgetTester tester,
    ) async {
      final sink = _RecordingAnalyticsSink();
      final analytics = AnalyticsService(sinks: <AnalyticsSink>[sink]);
      final launchedUris = <Uri>[];
      late BuildContext capturedContext;

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              capturedContext = context;
              return const Scaffold(body: SizedBox());
            },
          ),
        ),
      );

      final ok = await StreetViewLauncher.launchStreetView(
        capturedContext,
        spot: testSpot,
        analytics: analytics,
        isIOSOverride: false,
        canLaunchUrlFn: (uri) async => uri.scheme == 'https',
        launchUrlFn: (uri, mode) async {
          launchedUris.add(uri);
          expect(mode, LaunchMode.externalApplication);
          return true;
        },
      );
      expect(ok, isTrue);
      expect(launchedUris, hasLength(1));
      expect(launchedUris.single.scheme, 'https');
      expect(sink.events, hasLength(1));
      expect(sink.events.single.$1, 'street_view_opened');
      expect(sink.events.single.$2['platform'], 'android');
    });
  });

  group('SpotDetailsSheet pull-up expansion, Street View & Save', () {
    testWidgets(
      'expands on pull-up tap/swipe, collapses on swipe down, closes on second swipe down, and toggles Save',
      (WidgetTester tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.android;
        try {
          var streetViewTaps = 0;
          var saveTaps = 0;
          var closeTaps = 0;
          var isSaved = false;

          await tester.pumpWidget(
            MaterialApp(
              theme: MyApp.buildMaterialTheme(Brightness.light),
              home: StatefulBuilder(
                builder: (context, setState) => Scaffold(
                  body: Align(
                    alignment: Alignment.bottomCenter,
                    child: SpotDetailsSheet(
                      parkingSpot: testSpot,
                      isSaved: isSaved,
                      onNavigatePressed: () {},
                      onStreetViewPressed: () => streetViewTaps++,
                      onToggleSaved: () {
                        saveTaps++;
                        setState(() => isSaved = !isSaved);
                      },
                      onClose: () => closeTaps++,
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          // Collapsed initially: Street View button hidden behind pull-up handle.
          expect(find.text('Pull up for Street View'), findsOneWidget);
          expect(find.text('Street View'), findsNothing);

          // Expand via accessible handle button.
          await tester.tap(
            find.bySemanticsLabel('Expand spot details for Street View'),
          );
          await tester.pumpAndSettle();
          expect(find.text('Street View'), findsOneWidget);
          expect(find.text('Less details'), findsOneWidget);

          await tester.ensureVisible(find.text('Street View'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Street View'));
          await tester.pumpAndSettle();
          expect(streetViewTaps, 1);

          // Toggle bookmark button.
          await tester.tap(find.bySemanticsLabel('Save parking spot'));
          await tester.pumpAndSettle();
          expect(saveTaps, 1);
          expect(find.bySemanticsLabel('Remove saved spot'), findsOneWidget);

          // Swipe down once on handle collapses (does not close).
          await tester.fling(
            find.text('Less details'),
            const Offset(0, 180),
            600,
          );
          await tester.pumpAndSettle();
          expect(find.text('Street View'), findsNothing);
          expect(closeTaps, 0);

          // Swipe down again on handle closes the sheet.
          await tester.fling(
            find.text('Pull up for Street View'),
            const Offset(0, 180),
            600,
          );
          await tester.pumpAndSettle();
          expect(closeTaps, 1);
        } finally {
          debugDefaultTargetPlatformOverride = null;
        }
      },
    );

    testWidgets(
      'meets WCAG guidelines in expanded state across Android & iOS light/dark and 2.0x text scale',
      (WidgetTester tester) async {
        final configs =
            <(TargetPlatform, Brightness, AccessibilityGuideline)>[
              (
                TargetPlatform.android,
                Brightness.light,
                androidTapTargetGuideline,
              ),
              (
                TargetPlatform.android,
                Brightness.dark,
                androidTapTargetGuideline,
              ),
              (TargetPlatform.iOS, Brightness.light, iOSTapTargetGuideline),
              (TargetPlatform.iOS, Brightness.dark, iOSTapTargetGuideline),
            ];

        for (final (platform, brightness, tapGuideline) in configs) {
          final semanticsHandle = tester.ensureSemantics();
          debugDefaultTargetPlatformOverride = platform;
          tester.view.physicalSize = const Size(320, 480);
          tester.view.devicePixelRatio = 1.0;
          try {
            final sheet = Align(
              alignment: Alignment.bottomCenter,
              child: SpotDetailsSheet(
                parkingSpot: testSpot,
                initialExpanded: true,
                isSaved: true,
                onNavigatePressed: () {},
                onStreetViewPressed: () {},
                onToggleSaved: () {},
                onClose: () {},
              ),
            );

            await tester.pumpWidget(
              platform == TargetPlatform.iOS
                  ? CupertinoApp(
                      theme: MyApp.buildCupertinoTheme(brightness),
                      builder: (context, child) => MediaQuery(
                        data: MediaQuery.of(
                          context,
                        ).copyWith(textScaler: const TextScaler.linear(2.0)),
                        child: child!,
                      ),
                      home: CupertinoPageScaffold(child: sheet),
                    )
                  : MaterialApp(
                      theme: MyApp.buildMaterialTheme(brightness),
                      builder: (context, child) => MediaQuery(
                        data: MediaQuery.of(
                          context,
                        ).copyWith(textScaler: const TextScaler.linear(2.0)),
                        child: child!,
                      ),
                      home: Scaffold(body: sheet),
                    ),
            );
            await tester.pumpAndSettle();

            expect(tester.takeException(), isNull);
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
