import 'package:bikespotnyc/core/analytics/analytics_service.dart';
import 'package:bikespotnyc/core/models/parking_spot.dart';
import 'package:bikespotnyc/core/models/rack_type.dart';
import 'package:bikespotnyc/features/map/widgets/adaptive_fab.dart';
import 'package:bikespotnyc/features/spot_details/parking_spot_details.dart';
// ignore: deprecated_member_use
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _NoOpAnalyticsSink implements AnalyticsSink {
  @override
  Future<void> logEvent(String name, Map<String, Object> parameters) async {}
}

void main() {
  const testSpot = ParkingSpot(
    borough: 'Brooklyn',
    siteId: 'BK-204',
    rackType: RackType.uRack,
    latitude: 40.6782,
    longitude: -73.9442,
  );

  late AnalyticsService analyticsService;

  setUp(() {
    analyticsService = AnalyticsService(
      sinks: <AnalyticsSink>[_NoOpAnalyticsSink()],
    );
  });

  group('ParkingSpotDetails accessibility', () {
    testWidgets('meets Android tap target and labeled tap target guidelines', (
      WidgetTester tester,
    ) async {
      final semanticsHandle = tester.ensureSemantics();
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      try {
        await tester.pumpWidget(
          MaterialApp(
            home: ParkingSpotDetails(
              parkingSpot: testSpot,
              analyticsService: analyticsService,
            ),
          ),
        );
        await tester.pumpAndSettle();

        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      } finally {
        debugDefaultTargetPlatformOverride = null;
        semanticsHandle.dispose();
      }
    });

    testWidgets('meets iOS tap target and labeled tap target guidelines', (
      WidgetTester tester,
    ) async {
      final semanticsHandle = tester.ensureSemantics();
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      try {
        await tester.pumpWidget(
          CupertinoApp(
            home: ParkingSpotDetails(
              parkingSpot: testSpot,
              analyticsService: analyticsService,
            ),
          ),
        );
        await tester.pumpAndSettle();

        await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      } finally {
        debugDefaultTargetPlatformOverride = null;
        semanticsHandle.dispose();
      }
    });

    testWidgets('renders without overflow at 2.0x text scaling on Android', (
      WidgetTester tester,
    ) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      tester.view.physicalSize = const Size(320, 480);
      tester.view.devicePixelRatio = 1.0;
      try {
        await tester.pumpWidget(
          MaterialApp(
            builder: (context, child) {
              final data = MediaQuery.of(context).copyWith(
                textScaler: const TextScaler.linear(2.0),
              );
              return MediaQuery(data: data, child: child!);
            },
            home: ParkingSpotDetails(
              parkingSpot: testSpot,
              analyticsService: analyticsService,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('BK-204'), findsOneWidget);
        expect(find.text('Navigate'), findsOneWidget);
      } finally {
        tester.view.reset();
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('renders without overflow at 2.0x text scaling on iOS', (
      WidgetTester tester,
    ) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      tester.view.physicalSize = const Size(320, 480);
      tester.view.devicePixelRatio = 1.0;
      try {
        await tester.pumpWidget(
          CupertinoApp(
            builder: (context, child) {
              final data = MediaQuery.of(context).copyWith(
                textScaler: const TextScaler.linear(2.0),
              );
              return MediaQuery(data: data, child: child!);
            },
            home: ParkingSpotDetails(
              parkingSpot: testSpot,
              analyticsService: analyticsService,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('BK-204'), findsOneWidget);
        expect(find.text('Navigate'), findsOneWidget);
      } finally {
        tester.view.reset();
        debugDefaultTargetPlatformOverride = null;
      }
    });
  });

  group('AdaptiveFab accessibility', () {
    testWidgets('meets Android tap target and labeled tap target guidelines', (
      WidgetTester tester,
    ) async {
      final semanticsHandle = tester.ensureSemantics();
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      try {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              floatingActionButton: AdaptiveFab(onPressed: () {}),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      } finally {
        debugDefaultTargetPlatformOverride = null;
        semanticsHandle.dispose();
      }
    });

    testWidgets('meets iOS tap target and labeled tap target guidelines', (
      WidgetTester tester,
    ) async {
      final semanticsHandle = tester.ensureSemantics();
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      try {
        await tester.pumpWidget(
          CupertinoApp(
            home: CupertinoPageScaffold(
              child: Stack(
                children: <Widget>[AdaptiveFab(onPressed: () {})],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        expect(
          find.bySemanticsLabel('Center map on my location'),
          findsOneWidget,
        );
      } finally {
        debugDefaultTargetPlatformOverride = null;
        semanticsHandle.dispose();
      }
    });

    testWidgets('exposes fallback semantics label when rack image is missing', (
      WidgetTester tester,
    ) async {
      const missingAssetSpot = ParkingSpot(
        borough: 'Queens',
        siteId: 'QN-777',
        rackType: RackType.staple,
        latitude: 40.7282,
        longitude: -73.7949,
      );
      final semanticsHandle = tester.ensureSemantics();
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      try {
        await tester.pumpWidget(
          MaterialApp(
            home: ParkingSpotDetails(
              parkingSpot: missingAssetSpot,
              analyticsService: analyticsService,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.bySemanticsLabel('Rack photo unavailable'),
          findsOneWidget,
        );
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      } finally {
        debugDefaultTargetPlatformOverride = null;
        semanticsHandle.dispose();
      }
    });
  });
}
