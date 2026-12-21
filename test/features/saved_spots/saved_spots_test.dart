import 'dart:convert';

import 'package:bikespotnyc/core/models/parking_spot.dart';
import 'package:bikespotnyc/core/models/rack_type.dart';
import 'package:bikespotnyc/features/saved_spots/saved_spots_repository.dart';
import 'package:bikespotnyc/features/saved_spots/widgets/saved_spots_sheet.dart';
import 'package:bikespotnyc/main.dart';
// ignore: deprecated_member_use
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const spotA = ParkingSpot(
    borough: 'MN',
    boroughName: 'Manhattan',
    siteId: 'S.0032922',
    rackType: RackType.bikeCorral,
    latitude: 40.742924,
    longitude: -74.004198,
    ifoAddress: '400 W 17 Street',
    neighborhood: 'Chelsea-Hudson Yards',
  );

  const spotB = ParkingSpot(
    borough: 'BK',
    boroughName: 'Brooklyn',
    siteId: 'S.0007416',
    rackType: RackType.uRack,
    latitude: 40.676873,
    longitude: -73.980247,
    ifoAddress: '194 5 Ave',
    neighborhood: 'Park Slope',
  );

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('SavedSpotsRepository', () {
    test('persists saved spots across restarts ordered newest first and builds GeoJSON', () async {
      var now = DateTime.utc(2026, 12, 21, 10, 0);
      final repo = SavedSpotsRepository(
        prefsProvider: SharedPreferences.getInstance,
        clock: () => now,
      );

      expect(await repo.toggleSpot(spotA), isTrue);
      now = now.add(const Duration(minutes: 5));
      expect(await repo.toggleSpot(spotB), isTrue);

      final restarted = SavedSpotsRepository(
        prefsProvider: SharedPreferences.getInstance,
      );
      await restarted.load();
      expect(restarted.count, 2);
      expect(restarted.entries.first.spot.siteId, 'S.0007416');
      expect(restarted.isSaved('S.0032922'), isTrue);

      final decoded = jsonDecode(restarted.toGeoJsonString()) as Map;
      expect((decoded['features'] as List), hasLength(2));

      expect(await restarted.toggleSpot(spotA), isFalse);
      expect(restarted.count, 1);
      repo.dispose();
      restarted.dispose();
    });

    test('serializes concurrent toggles safely', () async {
      final repo = SavedSpotsRepository(
        prefsProvider: SharedPreferences.getInstance,
      );
      await Future.wait<bool>(<Future<bool>>[
        repo.toggleSpot(spotA),
        repo.toggleSpot(spotB),
      ]);
      expect(repo.count, 2);
      repo.dispose();
    });
  });

  group('SavedSpotsSheet accessibility & actions', () {
    testWidgets(
      'meets WCAG guidelines in light/dark mode on Android & iOS at 2.0x text scale',
      (WidgetTester tester) async {
        final repo = SavedSpotsRepository(
          prefsProvider: SharedPreferences.getInstance,
        );
        await repo.toggleSpot(spotA);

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
            var selectedCount = 0;
            final sheet = SavedSpotsSheet(
              repository: repo,
              userLatitude: 40.7429,
              userLongitude: -74.0000,
              onSpotSelected: (_) => selectedCount++,
              onNavigatePressed: (_) {},
              onRemovePressed: (_) {},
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
            expect(find.text('400 W 17 Street'), findsOneWidget);
            await tester.tap(find.text('400 W 17 Street'));
            expect(selectedCount, 1);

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
        repo.dispose();
      },
    );
  });
}
