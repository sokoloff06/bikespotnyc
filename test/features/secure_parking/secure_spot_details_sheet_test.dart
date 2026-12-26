import 'dart:ui' show Tristate;

import 'package:bikespotnyc/core/analytics/analytics_service.dart';
import 'package:bikespotnyc/core/models/secure_spot.dart';
import 'package:bikespotnyc/features/secure_parking/secure_booking_launcher.dart';
import 'package:bikespotnyc/features/secure_parking/widgets/secure_spot_details_sheet.dart';
import 'package:bikespotnyc/features/secure_parking/widgets/secure_tier_filter_bar.dart';
import 'package:bikespotnyc/main.dart';
// ignore: deprecated_member_use
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:url_launcher/url_launcher.dart';

class _RecordingSink implements AnalyticsSink {
  final List<(String, Map<String, Object>)> events =
      <(String, Map<String, Object>)>[];

  @override
  Future<void> logEvent(String name, Map<String, Object> parameters) async {
    events.add((name, Map<String, Object>.from(parameters)));
  }
}

const _podSpot = SecureSpot(
  secureId: 'oonee-atlantic-terminal',
  name: 'Oonee Pod — Atlantic Terminal',
  operator: 'Oonee',
  securityTier: SecurityTier.enclosedPod,
  latitude: 40.6844,
  longitude: -73.9776,
  address: '625 Atlantic Ave, Brooklyn, NY 11217',
  borough: 'Brooklyn',
  neighborhood: 'Fort Greene',
  priceSummary: 'Free / waitlist via Oonee',
  hours: '24/7',
  capacity: 20,
  ebikeAllowed: true,
  chargingAvailable: true,
  bookingUrl: 'https://www.oonee.us',
);

const _garageSpot = SecureSpot(
  secureId: 'dcwp-0365792-dca',
  name: 'Carmel Garage, INC.',
  operator: 'Carmel Garage, INC.',
  securityTier: SecurityTier.staffedGarage,
  latitude: 40.724968,
  longitude: -73.84731,
  address: '6861 Yellowstone Boulevard, Queens, NY 11375',
  borough: 'Queens',
  priceSummary: 'Paid garage · Verify rates & access',
  hours: 'Hours vary — check garage',
  capacity: 8,
  contactPhone: '718-544-2322',
  ebikeAllowed: null,
);

const _shelterSpot = SecureSpot(
  secureId: 'shelter-bs1001',
  name: 'DOT Bike Shelter — Dekalb Ave & Flatbush Ave',
  operator: 'NYC DOT / JCDecaux',
  securityTier: SecurityTier.coveredShelter,
  latitude: 40.689851,
  longitude: -73.981096,
  address: 'Dekalb Ave & Flatbush Ave, Brooklyn, NY',
  borough: 'Brooklyn',
  neighborhood: 'Fort Greene',
  priceSummary: 'Free · Open covered racks',
  hours: '24/7',
  capacity: 8,
  ebikeAllowed: true,
);

void main() {
  group('SecureBookingLauncher', () {
    test('validates http/https URIs and rejects invalid schemes', () {
      expect(SecureBookingLauncher.parseValidBookingUri('https://www.oonee.us'), isNotNull);
      expect(SecureBookingLauncher.parseValidBookingUri('http://example.com/book'), isNotNull);
      expect(SecureBookingLauncher.parseValidBookingUri('javascript:alert(1)'), isNull);
      expect(SecureBookingLauncher.parseValidBookingUri('not-a-url'), isNull);
      expect(SecureBookingLauncher.parseValidBookingUri(''), isNull);
      expect(SecureBookingLauncher.parseValidBookingUri(null), isNull);
    });

    testWidgets('launches external booking URL and logs secure_hub_booking_opened once', (
      WidgetTester tester,
    ) async {
      final sink = _RecordingSink();
      final analytics = AnalyticsService(sinks: <AnalyticsSink>[sink]);
      Uri? launchedUri;
      LaunchMode? launchedMode;
      late BuildContext capturedContext;

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              capturedContext = context;
              return const Scaffold(body: SizedBox.shrink());
            },
          ),
        ),
      );

      final ok = await SecureBookingLauncher.launchBookingUrl(
        capturedContext,
        spot: _podSpot,
        analytics: analytics,
        isIOSOverride: false,
        canLaunchUrlFn: (_) async => true,
        launchUrlFn: (uri, mode) async {
          launchedUri = uri;
          launchedMode = mode;
          return true;
        },
      );

      expect(ok, isTrue);
      expect(launchedUri, Uri.parse('https://www.oonee.us'));
      expect(launchedMode, LaunchMode.externalApplication);
      expect(sink.events, hasLength(1));
      expect(sink.events.single.$1, 'secure_hub_booking_opened');
      expect(sink.events.single.$2, <String, Object>{
        'secure_id': 'oonee-atlantic-terminal',
        'operator': 'Oonee',
        'security_tier': 'enclosed_pod',
      });

      // Failed launch reports error cleanly.
      String? errorMessage;
      final failed = await SecureBookingLauncher.launchBookingUrl(
        capturedContext,
        spot: _garageSpot,
        analytics: analytics,
        isIOSOverride: false,
        onErrorMessage: (msg) => errorMessage = msg,
      );
      expect(failed, isFalse);
      expect(errorMessage, isNotNull);
    });
  });

  group('SecureTierFilterBar', () {
    testWidgets('switches tiers, ignores re-taps, and meets Android/iOS WCAG', (
      WidgetTester tester,
    ) async {
      for (final (platform, guideline) in <(TargetPlatform, AccessibilityGuideline)>[
        (TargetPlatform.android, androidTapTargetGuideline),
        (TargetPlatform.iOS, iOSTapTargetGuideline),
      ]) {
        final semanticsHandle = tester.ensureSemantics();
        debugDefaultTargetPlatformOverride = platform;
        try {
          SecurityTier? selected;
          final changes = <SecurityTier?>[];
          Widget wrap(Widget child) => platform == TargetPlatform.iOS
              ? CupertinoApp(
                  theme: MyApp.buildCupertinoTheme(Brightness.light),
                  home: CupertinoPageScaffold(child: SafeArea(child: child)),
                )
              : MaterialApp(
                  theme: MyApp.buildMaterialTheme(Brightness.light),
                  home: Scaffold(body: SafeArea(child: child)),
                );

          await tester.pumpWidget(
            wrap(
              StatefulBuilder(
                builder: (context, setState) => SecureTierFilterBar(
                  selectedTier: selected,
                  onTierSelected: (next) {
                    changes.add(next);
                    setState(() => selected = next);
                  },
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(
            tester
                .getSemantics(find.bySemanticsLabel('All sheltered bike parking'))
                .flagsCollection
                .isSelected,
            Tristate.isTrue,
          );
          expect(find.text('Garages'), findsNothing);
          expect(find.text('Pods'), findsOneWidget);
          expect(find.text('Shelters'), findsOneWidget);

          await tester.tap(find.text('All Sheltered'));
          await tester.pumpAndSettle();
          expect(changes, isEmpty);

          await tester.ensureVisible(find.text('Pods'));
          await tester.tap(find.text('Pods'));
          await tester.pumpAndSettle();
          expect(changes, <SecurityTier?>[SecurityTier.enclosedPod]);

          await tester.tap(find.text('Pods'));
          await tester.pumpAndSettle();
          expect(changes, <SecurityTier?>[SecurityTier.enclosedPod]);

          await expectLater(tester, meetsGuideline(guideline));
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
          await expectLater(tester, meetsGuideline(textContrastGuideline));
        } finally {
          debugDefaultTargetPlatformOverride = null;
          semanticsHandle.dispose();
        }
      }
    });
  });

  group('SecureSpotDetailsSheet WCAG & behavior', () {
    testWidgets('meets Android and iOS light/dark WCAG checks for pods and garages and triggers callbacks', (
      WidgetTester tester,
    ) async {
      for (final spot in <SecureSpot>[_podSpot, _garageSpot]) {
        for (final (platform, guideline) in <(TargetPlatform, AccessibilityGuideline)>[
          (TargetPlatform.android, androidTapTargetGuideline),
          (TargetPlatform.iOS, iOSTapTargetGuideline),
        ]) {
          for (final brightness in <Brightness>[Brightness.light, Brightness.dark]) {
            final semanticsHandle = tester.ensureSemantics();
            debugDefaultTargetPlatformOverride = platform;
            try {
              var navCount = 0;
              var bookingCount = 0;
              var svCount = 0;
              var saveCount = 0;
              var closeCount = 0;

              final sheet = SecureSpotDetailsSheet(
                key: ValueKey<String>('${spot.secureId}-$platform-$brightness'),
                secureSpot: spot,
                onNavigatePressed: () => navCount++,
                onOpenBookingPressed: spot.bookingUrl == null
                    ? null
                    : () => bookingCount++,
                onStreetViewPressed: () => svCount++,
                onToggleSaved: () => saveCount++,
                onClose: () => closeCount++,
              );

              await tester.pumpWidget(const SizedBox.shrink());
              await tester.pumpWidget(
                platform == TargetPlatform.iOS
                    ? CupertinoApp(
                        theme: MyApp.buildCupertinoTheme(brightness),
                        home: CupertinoPageScaffold(
                          child: Align(
                            alignment: Alignment.bottomCenter,
                            child: sheet,
                          ),
                        ),
                      )
                    : MaterialApp(
                        theme: MyApp.buildMaterialTheme(brightness),
                        home: Scaffold(
                          body: Align(
                            alignment: Alignment.bottomCenter,
                            child: sheet,
                          ),
                        ),
                      ),
              );
              await tester.pumpAndSettle();

              expect(find.text(spot.name), findsOneWidget);
              if (spot.securityTier == SecurityTier.enclosedPod) {
                expect(find.text('Charging available'), findsOneWidget);
                expect(find.text('Open Provider App / Info'), findsOneWidget);
              } else {
                expect(
                  find.textContaining('NYC Local Law 51 (§ 20-327.1)'),
                  findsOneWidget,
                );
              }

              await expectLater(tester, meetsGuideline(guideline));
              await expectLater(
                tester,
                meetsGuideline(labeledTapTargetGuideline),
              );
              await expectLater(tester, meetsGuideline(textContrastGuideline));

              await tester.tap(find.text('Navigate'));
              await tester.tap(find.bySemanticsLabel('Save parking spot'));
              await tester.tap(
                find.bySemanticsLabel('Close secure parking details'),
              );
              if (spot.bookingUrl != null) {
                await tester.ensureVisible(
                  find.text('Open Provider App / Info'),
                );
                await tester.tap(find.text('Open Provider App / Info'));
              }
              await tester.ensureVisible(find.text('Street View'));
              await tester.tap(find.text('Street View'));
              await tester.pumpAndSettle();

              expect(navCount, 1);
              expect(saveCount, 1);
              expect(bookingCount, spot.bookingUrl != null ? 1 : 0);
              expect(svCount, 1);
              expect(closeCount, 1);
            } finally {
              debugDefaultTargetPlatformOverride = null;
              semanticsHandle.dispose();
            }
          }
        }
      }
    });

    testWidgets('renders all 3 tiers without overflow at 2.0x text scale on 320x480 and shows Local Law 51 caveat on garages', (
      WidgetTester tester,
    ) async {
      for (final spot in <SecureSpot>[_podSpot, _garageSpot, _shelterSpot]) {
        debugDefaultTargetPlatformOverride = TargetPlatform.android;
        tester.view.physicalSize = const Size(320, 480);
        tester.view.devicePixelRatio = 1.0;
        try {
          var closed = false;
          await tester.pumpWidget(
            MaterialApp(
              theme: MyApp.buildMaterialTheme(Brightness.light),
              builder: (context, child) {
                return MediaQuery(
                  data: MediaQuery.of(context)
                      .copyWith(textScaler: const TextScaler.linear(2.0)),
                  child: child!,
                );
              },
              home: Scaffold(
                body: Align(
                  alignment: Alignment.bottomCenter,
                  child: SecureSpotDetailsSheet(
                    secureSpot: spot,
                    onNavigatePressed: () {},
                    onOpenBookingPressed: spot.bookingUrl == null ? null : () {},
                    onStreetViewPressed: () {},
                    onToggleSaved: () {},
                    onClose: () => closed = true,
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);

          if (spot.securityTier == SecurityTier.staffedGarage) {
            expect(
              find.textContaining('NYC Local Law 51 (§ 20-327.1)'),
              findsOneWidget,
            );
            expect(find.text('Phone: 718-544-2322'), findsOneWidget);
          } else {
            expect(
              find.textContaining('NYC Local Law 51 (§ 20-327.1)'),
              findsNothing,
            );
          }

          await tester.drag(
            find.byKey(const ValueKey('secureDetailsDragHandle')),
            const Offset(0, 120),
          );
          await tester.pumpAndSettle();
          expect(closed, isTrue);
        } finally {
          tester.view.reset();
          debugDefaultTargetPlatformOverride = null;
        }
      }
    });
  });
}
