import 'package:bikespotnyc/core/models/parking_spot.dart';
import 'package:bikespotnyc/core/models/rack_type.dart';
import 'package:bikespotnyc/features/spot_details/street_metadata_formatter.dart';
import 'package:bikespotnyc/features/spot_details/widgets/spot_details_sheet.dart';
import 'package:bikespotnyc/main.dart';
// ignore: deprecated_member_use
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ParkingSpot & StreetMetadataFormatter', () {
    test(
      'formats Bike Corral S.0032922 properties with street title, cross-streets, neighborhood & install year',
      () {
        final spot = ParkingSpot.fromJson(<String, dynamic>{
          'site_id': 'S.0032922',
          'borough': 'MN',
          'boroname': 'Manhattan',
          'ntaname': 'Chelsea-Hudson Yards',
          'ifoaddress': '400 W 17 Street',
          'onstreet': 'W 17 Street',
          'fromstreet': '9 Avenue',
          'tostreet': '10 Avenue',
          'side_of_st': 'S',
          'program': 'Bike Corral',
          'racktype': 'Bike Corral',
          'date_inst': '2022/12/20',
          'latitude': '40.742924',
          'longitude': '-74.004198',
        });

        expect(StreetMetadataFormatter.primaryTitle(spot), '400 W 17 Street');
        expect(
          StreetMetadataFormatter.crossStreetSubtitle(spot),
          'South side · 9 Avenue – 10 Avenue',
        );
        expect(
          StreetMetadataFormatter.neighborhoodLine(spot),
          'Chelsea-Hudson Yards, Manhattan',
        );
        expect(StreetMetadataFormatter.installYear(spot), '2022');
        expect(StreetMetadataFormatter.showsSecondarySiteId(spot), isTrue);
      },
    );

    test(
      'normalizes ALL-CAPS NYC DOT street strings S.0000665 and omits 1900/01/01 unknown-date sentinel',
      () {
        final spot = ParkingSpot.fromJson(<String, dynamic>{
          'site_id': 'S.0000665',
          'borough': 'MN',
          'boroname': 'Manhattan',
          'ntaname': 'Chelsea-Hudson Yards',
          'ifoaddress': '672 W 34 ST',
          'onstreet': 'W 34 ST',
          'fromstreet': '11 AV',
          'tostreet': '12 AV',
          'side_of_st': null,
          'program': 'Bike Racks',
          'racktype': 'Large Hoop',
          'date_inst': '1900/01/01',
          'latitude': '40.756616',
          'longitude': '-74.004197',
        });

        expect(StreetMetadataFormatter.primaryTitle(spot), '672 W 34 St');
        expect(
          StreetMetadataFormatter.crossStreetSubtitle(spot),
          'Between 11 Ave & 12 Ave',
        );
        expect(StreetMetadataFormatter.installYear(spot), isNull);
        expect(StreetMetadataFormatter.showsSecondarySiteId(spot), isTrue);
      },
    );

    test(
      'falls back cleanly to onstreet when ifoaddress is null (S.0026204) and handles null cross-streets (S.0005477)',
      () {
        final noIfo = ParkingSpot.fromJson(<String, dynamic>{
          'site_id': 'S.0026204',
          'borough': 'MN',
          'boroname': 'Manhattan',
          'ntaname': "Hell's Kitchen",
          'ifoaddress': null,
          'onstreet': '10 Avenue',
          'fromstreet': 'W 48 Street',
          'tostreet': 'W 49 Street',
          'side_of_st': 'E',
          'racktype': 'Large Hoop',
          'date_inst': '2021/04/30',
          'latitude': '40.76349',
          'longitude': '-73.992514',
        });

        expect(StreetMetadataFormatter.primaryTitle(noIfo), '10 Avenue');
        expect(
          StreetMetadataFormatter.crossStreetSubtitle(noIfo),
          'East side · W 48 Street – W 49 Street',
        );
        expect(
          StreetMetadataFormatter.neighborhoodLine(noIfo),
          "Hell's Kitchen, Manhattan",
        );

        final sparse = ParkingSpot.fromJson(<String, dynamic>{
          'site_id': 'S.0005477',
          'borough': 'MN',
          'boroname': 'Manhattan',
          'ntaname': 'Midtown-Times Square',
          'ifoaddress': '8 E 50 ST',
          'onstreet': null,
          'fromstreet': null,
          'tostreet': null,
          'side_of_st': 'S',
          'racktype': 'U Rack',
          'date_inst': '2009/03/18',
          'latitude': '40.758345',
          'longitude': '-73.976859',
        });

        expect(StreetMetadataFormatter.primaryTitle(sparse), '8 E 50 St');
        expect(StreetMetadataFormatter.crossStreetSubtitle(sparse), 'South side');
        expect(StreetMetadataFormatter.installYear(sparse), '2009');
      },
    );

    test(
      'falls back to siteId and geometry coordinates when street metadata or numeric props are absent',
      () {
        const legacySpot = ParkingSpot(
          borough: 'BK',
          siteId: 'BK-204',
          rackType: RackType.uRack,
          latitude: 40.6782,
          longitude: -73.9442,
        );

        expect(StreetMetadataFormatter.primaryTitle(legacySpot), 'BK-204');
        expect(StreetMetadataFormatter.crossStreetSubtitle(legacySpot), isNull);
        expect(StreetMetadataFormatter.neighborhoodLine(legacySpot), 'Brooklyn');
        expect(
          StreetMetadataFormatter.showsSecondarySiteId(legacySpot),
          isFalse,
        );

        final fromGeometry = ParkingSpot.fromJson(
          <String, dynamic>{
            'borough': 'QN',
            'site_id': 'QN-10',
            'racktype': 'Small Hoop',
          },
          geometry: <String?, Object?>{
            'type': 'Point',
            'coordinates': <double>[-73.9174, 40.7409],
          },
        );
        expect(fromGeometry.latitude, closeTo(40.7409, 1e-6));
        expect(fromGeometry.longitude, closeTo(-73.9174, 1e-6));
      },
    );
  });

  group('SpotDetailsSheet behavior & accessibility', () {
    final corralSpot = ParkingSpot.fromJson(<String, dynamic>{
      'site_id': 'S.0032922',
      'borough': 'MN',
      'boroname': 'Manhattan',
      'ntaname': 'Chelsea-Hudson Yards',
      'ifoaddress': '400 W 17 Street',
      'onstreet': 'W 17 Street',
      'fromstreet': '9 Avenue',
      'tostreet': '10 Avenue',
      'side_of_st': 'S',
      'program': 'Bike Corral',
      'racktype': 'Bike Corral',
      'date_inst': '2022/12/20',
      'latitude': '40.742924',
      'longitude': '-74.004198',
    });

    testWidgets(
      'meets Android tap targets, labeled targets, and contrast in light and dark themes',
      (WidgetTester tester) async {
        final semanticsHandle = tester.ensureSemantics();
        debugDefaultTargetPlatformOverride = TargetPlatform.android;
        try {
          for (final brightness in <Brightness>[
            Brightness.light,
            Brightness.dark,
          ]) {
            var navigated = 0;
            var closed = 0;

            await tester.pumpWidget(
              MaterialApp(
                theme: MyApp.buildMaterialTheme(brightness),
                home: Scaffold(
                  body: Align(
                    alignment: Alignment.bottomCenter,
                    child: SpotDetailsSheet(
                      parkingSpot: corralSpot,
                      onNavigatePressed: () => navigated++,
                      onClose: () => closed++,
                    ),
                  ),
                ),
              ),
            );
            await tester.pumpAndSettle();

            expect(find.text('400 W 17 Street'), findsOneWidget);
            expect(
              find.text('South side · 9 Avenue – 10 Avenue'),
              findsOneWidget,
            );
            expect(
              find.text('Chelsea-Hudson Yards, Manhattan · Site S.0032922'),
              findsOneWidget,
            );
            final headerNode = tester.getSemantics(
              find.bySemanticsLabel('400 W 17 Street'),
            );
            expect(headerNode.flagsCollection.isHeader, isTrue);
            expect(headerNode.label, '400 W 17 Street');

            await tester.tap(find.text('Navigate'));
            await tester.pumpAndSettle();
            expect(navigated, 1);

            await tester.tap(find.bySemanticsLabel('Close spot details'));
            await tester.pumpAndSettle();
            expect(closed, 1);

            await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
            await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
            await expectLater(tester, meetsGuideline(textContrastGuideline));
          }
        } finally {
          debugDefaultTargetPlatformOverride = null;
          semanticsHandle.dispose();
        }
      },
    );

    testWidgets(
      'meets iOS tap targets, labeled targets, and contrast in light and dark themes',
      (WidgetTester tester) async {
        final semanticsHandle = tester.ensureSemantics();
        debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
        try {
          for (final brightness in <Brightness>[
            Brightness.light,
            Brightness.dark,
          ]) {
            var navigated = 0;
            var closed = 0;

            await tester.pumpWidget(
              CupertinoApp(
                theme: MyApp.buildCupertinoTheme(brightness),
                home: CupertinoPageScaffold(
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    child: SpotDetailsSheet(
                      parkingSpot: corralSpot,
                      onNavigatePressed: () => navigated++,
                      onClose: () => closed++,
                    ),
                  ),
                ),
              ),
            );
            await tester.pumpAndSettle();

            await tester.tap(find.text('Navigate'));
            await tester.pumpAndSettle();
            expect(navigated, 1);

            await tester.tap(find.bySemanticsLabel('Close spot details'));
            await tester.pumpAndSettle();
            expect(closed, 1);

            await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
            await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
            await expectLater(tester, meetsGuideline(textContrastGuideline));
          }
        } finally {
          debugDefaultTargetPlatformOverride = null;
          semanticsHandle.dispose();
        }
      },
    );

    testWidgets(
      'renders fallback image semantics and zero overflow at 2.0x text scale on 320x480',
      (WidgetTester tester) async {
        const missingAssetSpot = ParkingSpot(
          borough: 'QN',
          siteId: 'QN-777',
          rackType: RackType.staple,
          latitude: 40.7282,
          longitude: -73.7949,
          ifoAddress: '47-20 47 Ave',
          neighborhood: 'Sunnyside',
        );

        for (final platform in <TargetPlatform>[
          TargetPlatform.android,
          TargetPlatform.iOS,
        ]) {
          final semanticsHandle = tester.ensureSemantics();
          debugDefaultTargetPlatformOverride = platform;
          tester.view.physicalSize = const Size(320, 480);
          tester.view.devicePixelRatio = 1.0;
          try {
            final sheet = Align(
              alignment: Alignment.bottomCenter,
              child: SpotDetailsSheet(
                parkingSpot: missingAssetSpot,
                onNavigatePressed: () {},
                onClose: () {},
              ),
            );

            await tester.pumpWidget(
              platform == TargetPlatform.iOS
                  ? CupertinoApp(
                      theme: MyApp.buildCupertinoTheme(Brightness.dark),
                      builder: (context, child) {
                        final data = MediaQuery.of(
                          context,
                        ).copyWith(textScaler: const TextScaler.linear(2.0));
                        return MediaQuery(data: data, child: child!);
                      },
                      home: CupertinoPageScaffold(child: sheet),
                    )
                  : MaterialApp(
                      theme: MyApp.buildMaterialTheme(Brightness.dark),
                      builder: (context, child) {
                        final data = MediaQuery.of(
                          context,
                        ).copyWith(textScaler: const TextScaler.linear(2.0));
                        return MediaQuery(data: data, child: child!);
                      },
                      home: Scaffold(body: sheet),
                    ),
            );
            await tester.pumpAndSettle();

            expect(tester.takeException(), isNull);
            expect(
              find.bySemanticsLabel('Rack photo unavailable'),
              findsOneWidget,
            );
            expect(find.text('47-20 47 Ave'), findsOneWidget);
            expect(find.text('Navigate'), findsOneWidget);
          } finally {
            tester.view.reset();
            debugDefaultTargetPlatformOverride = null;
            semanticsHandle.dispose();
          }
        }
      },
    );

    test(
      'all bundled rack photos use Android-safe formats without AVIF and load cleanly',
      () async {
        TestWidgetsFlutterBinding.ensureInitialized();
        const bundledTypes = <RackType>[
          RackType.largeHoop,
          RackType.smallHoop,
          RackType.uRack,
          RackType.wave,
          RackType.bikeCorral,
          RackType.sled,
          RackType.opal,
          RackType.byrne,
        ];

        for (final type in RackType.values) {
          expect(type.imagePath.toLowerCase(), isNot(endsWith('.avif')));
        }
        for (final type in bundledTypes) {
          final data = await rootBundle.load(type.imagePath);
          expect(data.lengthInBytes, greaterThan(0), reason: type.imagePath);
        }
      },
    );
  });
}
