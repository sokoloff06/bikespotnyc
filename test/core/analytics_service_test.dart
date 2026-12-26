import 'package:bikespotnyc/core/analytics/analytics_service.dart';
import 'package:bikespotnyc/core/models/parking_spot.dart';
import 'package:bikespotnyc/core/models/rack_type.dart';
import 'package:bikespotnyc/core/models/secure_spot.dart';
import 'package:bikespotnyc/features/spot_details/parking_spot_details.dart';
// ignore: deprecated_member_use
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _LoggedEvent {
  final String name;
  final Map<String, Object> parameters;

  const _LoggedEvent(this.name, this.parameters);
}

class _RecordingAnalyticsSink implements AnalyticsSink {
  final List<_LoggedEvent> events = <_LoggedEvent>[];

  @override
  Future<void> logEvent(String name, Map<String, Object> parameters) async {
    events.add(_LoggedEvent(name, Map<String, Object>.from(parameters)));
  }
}

class _ThrowingAnalyticsSink implements AnalyticsSink {
  final bool throwAsync;
  final Object error;

  _ThrowingAnalyticsSink({
    required this.error,
    this.throwAsync = false,
  });

  @override
  Future<void> logEvent(String name, Map<String, Object> parameters) async {
    if (throwAsync) {
      return Future<void>.error(error);
    }
    throw error;
  }
}

void main() {
  const testSpot = ParkingSpot(
    borough: 'Manhattan',
    siteId: 'MN-101',
    rackType: RackType.largeHoop,
    latitude: 40.7128,
    longitude: -74.0060,
  );

  group('ParkingSpot.fromJson', () {
    test('parses both string and numeric coordinates safely', () {
      final fromStrings = ParkingSpot.fromJson(<String, dynamic>{
        'borough': 'Brooklyn',
        'site_id': 'BK-42',
        'racktype': 'U-RACK',
        'latitude': '40.6782',
        'longitude': '-73.9442',
      });
      expect(fromStrings.borough, 'Brooklyn');
      expect(fromStrings.siteId, 'BK-42');
      expect(fromStrings.rackType, RackType.uRack);
      expect(fromStrings.latitude, closeTo(40.6782, 1e-6));
      expect(fromStrings.longitude, closeTo(-73.9442, 1e-6));

      final fromNumbers = ParkingSpot.fromJson(<String, dynamic>{
        'borough': 'Queens',
        'site_id': 'QN-99',
        'racktype': 'Wave',
        'latitude': 40.7282,
        'longitude': -73.7949,
      });
      expect(fromNumbers.rackType, RackType.wave);
      expect(fromNumbers.latitude, closeTo(40.7282, 1e-6));
      expect(fromNumbers.longitude, closeTo(-73.7949, 1e-6));
    });
  });

  group('AnalyticsService', () {
    test('dispatches parking_details and navigation to all sinks', () async {
      final sinkA = _RecordingAnalyticsSink();
      final sinkB = _RecordingAnalyticsSink();
      final service = AnalyticsService(sinks: <AnalyticsSink>[sinkA, sinkB]);

      await service.logParkingDetailsViewed(testSpot);
      await service.logNavigationStarted(testSpot);

      for (final sink in < _RecordingAnalyticsSink>[sinkA, sinkB]) {
        expect(sink.events, hasLength(2));
        expect(sink.events[0].name, 'parking_details');
        expect(sink.events[0].parameters, <String, Object>{
          'borough': 'Manhattan',
          'site_id': 'MN-101',
          'rack_type': 'Large Hoop',
        });
        expect(sink.events[1].name, 'navigation');
        expect(sink.events[1].parameters, <String, Object>{
          'borough': 'Manhattan',
          'site_id': 'MN-101',
          'rack_type': 'Large Hoop',
        });
      }
    });

    test('isolates sync and async sink errors so healthy sinks still run', () async {
      final capturedErrors = <Object>[];
      final healthySink = _RecordingAnalyticsSink();
      final service = AnalyticsService(
        sinks: <AnalyticsSink>[
          _ThrowingAnalyticsSink(error: StateError('sync failure')),
          _ThrowingAnalyticsSink(
            error: Exception('async failure'),
            throwAsync: true,
          ),
          healthySink,
        ],
        onError: (error, _) => capturedErrors.add(error),
      );

      await service.logParkingDetailsViewed(testSpot);

      expect(capturedErrors, hasLength(2));
      expect(capturedErrors[0], isA<StateError>());
      expect(capturedErrors[1], isA<Exception>());
      expect(healthySink.events, hasLength(1));
      expect(healthySink.events.single.name, 'parking_details');
    });

    test('never throws even when sink fails without onError callback', () async {
      final healthySink = _RecordingAnalyticsSink();
      final service = AnalyticsService(
        sinks: <AnalyticsSink>[
          _ThrowingAnalyticsSink(error: StateError('unhandled')),
          healthySink,
        ],
      );

      await expectLater(service.logNavigationStarted(testSpot), completes);
      expect(healthySink.events, hasLength(1));
      expect(healthySink.events.single.name, 'navigation');
    });

    test(
      'dispatches review_prompt_shown, review_prompt_action, and map_filter_changed to all sinks',
      () async {
        final sinkA = _RecordingAnalyticsSink();
        final sinkB = _RecordingAnalyticsSink();
        final service = AnalyticsService(sinks: <AnalyticsSink>[sinkA, sinkB]);

        await service.logReviewPromptShown(variant: 'indie_v1', navCount: 3);
        await service.logReviewPromptAction(
          action: 'rate_app',
          variant: 'indie_v1',
          navCount: 3,
        );
        await service.logMapFilterChanged(filter: 'u_rack');

        for (final sink in <_RecordingAnalyticsSink>[sinkA, sinkB]) {
          expect(sink.events, hasLength(3));
          expect(sink.events[0].name, 'review_prompt_shown');
          expect(sink.events[0].parameters, <String, Object>{
            'variant': 'indie_v1',
            'nav_count': 3,
          });
          expect(sink.events[1].name, 'review_prompt_action');
          expect(sink.events[1].parameters, <String, Object>{
            'action': 'rate_app',
            'variant': 'indie_v1',
            'nav_count': 3,
          });
          expect(sink.events[2].name, 'map_filter_changed');
          expect(sink.events[2].parameters, <String, Object>{
            'filter': 'u_rack',
          });
        }
      },
    );

    test(
      'isolates sync and async sink errors for Wave 2 events so healthy sinks still run',
      () async {
        final capturedErrors = <Object>[];
        final healthySink = _RecordingAnalyticsSink();
        final service = AnalyticsService(
          sinks: <AnalyticsSink>[
            _ThrowingAnalyticsSink(error: StateError('sync failure')),
            _ThrowingAnalyticsSink(
              error: Exception('async failure'),
              throwAsync: true,
            ),
            healthySink,
          ],
          onError: (error, _) => capturedErrors.add(error),
        );

        await service.logReviewPromptShown(variant: 'indie_v1', navCount: 2);
        await service.logReviewPromptAction(
          action: 'share_app',
          variant: 'indie_v1',
          navCount: 2,
        );
        await service.logMapFilterChanged(filter: 'covered');

        expect(capturedErrors, hasLength(6));
        expect(capturedErrors[0], isA<StateError>());
        expect(capturedErrors[1], isA<Exception>());
        expect(capturedErrors[2], isA<StateError>());
        expect(capturedErrors[3], isA<Exception>());
        expect(capturedErrors[4], isA<StateError>());
        expect(capturedErrors[5], isA<Exception>());

        expect(healthySink.events, hasLength(3));
        expect(healthySink.events[0].name, 'review_prompt_shown');
        expect(healthySink.events[0].parameters, <String, Object>{
          'variant': 'indie_v1',
          'nav_count': 2,
        });
        expect(healthySink.events[1].name, 'review_prompt_action');
        expect(healthySink.events[1].parameters, <String, Object>{
          'action': 'share_app',
          'variant': 'indie_v1',
          'nav_count': 2,
        });
        expect(healthySink.events[2].name, 'map_filter_changed');
        expect(healthySink.events[2].parameters, <String, Object>{
          'filter': 'covered',
        });
      },
    );

    test(
      'never throws on Wave 2 events when sink fails without onError callback',
      () async {
        final healthySink = _RecordingAnalyticsSink();
        final service = AnalyticsService(
          sinks: <AnalyticsSink>[
            _ThrowingAnalyticsSink(error: StateError('unhandled')),
            _ThrowingAnalyticsSink(
              error: Exception('unhandled async'),
              throwAsync: true,
            ),
            healthySink,
          ],
        );

        await expectLater(
          service.logReviewPromptShown(variant: 'indie_v1', navCount: 1),
          completes,
        );
        await expectLater(
          service.logReviewPromptAction(
            action: 'dismiss',
            variant: 'indie_v1',
            navCount: 1,
          ),
          completes,
        );
        await expectLater(
          service.logMapFilterChanged(filter: 'all'),
          completes,
        );

        expect(healthySink.events, hasLength(3));
        expect(
          healthySink.events.map((e) => e.name).toList(),
          <String>[
            'review_prompt_shown',
            'review_prompt_action',
            'map_filter_changed',
          ],
        );
      },
    );

    test(
      'dispatches secure_layer_toggled (string enabled) and secure_hub_booking_opened with sink error isolation',
      () async {
        final capturedErrors = <Object>[];
        final healthySink = _RecordingAnalyticsSink();
        final service = AnalyticsService(
          sinks: <AnalyticsSink>[
            _ThrowingAnalyticsSink(error: StateError('sync failure')),
            healthySink,
          ],
          onError: (error, _) => capturedErrors.add(error),
        );
        const secureSpot = SecureSpot(
          secureId: 'oonee-test',
          name: 'Oonee Test',
          operator: 'Oonee',
          securityTier: SecurityTier.enclosedPod,
          latitude: 40.7,
          longitude: -73.98,
          address: '1 Main St',
        );

        await service.logSecureLayerToggled(enabled: true, tierFilter: 'all');
        await service.logSecureLayerToggled(
          enabled: false,
          tierFilter: 'enclosed_pod',
        );
        await service.logSecureHubBookingOpened(secureSpot);

        expect(capturedErrors, hasLength(3));
        expect(healthySink.events, hasLength(3));
        expect(healthySink.events[0].name, 'secure_layer_toggled');
        expect(healthySink.events[0].parameters, <String, Object>{
          'enabled': 'true',
          'tier_filter': 'all',
        });
        expect(healthySink.events[1].parameters, <String, Object>{
          'enabled': 'false',
          'tier_filter': 'enclosed_pod',
        });
        expect(healthySink.events[2].name, 'secure_hub_booking_opened');
        expect(healthySink.events[2].parameters, <String, Object>{
          'secure_id': 'oonee-test',
          'operator': 'Oonee',
          'security_tier': 'enclosed_pod',
        });
      },
    );
  });

  group('ParkingSpotDetails analytics lifecycle', () {
    testWidgets(
      'emits 0 parking_details events across repeated build() rebuilds on Android',
      (WidgetTester tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.android;
        try {
          final sink = _RecordingAnalyticsSink();
          final analytics = AnalyticsService(sinks: <AnalyticsSink>[sink]);
          var rebuildCount = 0;
          late StateSetter triggerRebuild;

          await tester.pumpWidget(
            MaterialApp(
              home: StatefulBuilder(
                builder: (context, setState) {
                  triggerRebuild = setState;
                  return Stack(
                    children: <Widget>[
                      ParkingSpotDetails(
                        key: ValueKey<int>(rebuildCount),
                        parkingSpot: testSpot,
                        analyticsService: analytics,
                      ),
                    ],
                  );
                },
              ),
            ),
          );

          for (var i = 0; i < 4; i++) {
            triggerRebuild(() {
              rebuildCount++;
            });
            await tester.pump();
          }

          expect(
            sink.events.where((event) => event.name == 'parking_details'),
            isEmpty,
          );
        } finally {
          debugDefaultTargetPlatformOverride = null;
        }
      },
    );

    testWidgets(
      'emits 0 parking_details events across repeated build() rebuilds on iOS',
      (WidgetTester tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
        try {
          final sink = _RecordingAnalyticsSink();
          final analytics = AnalyticsService(sinks: <AnalyticsSink>[sink]);
          var rebuildCount = 0;
          late StateSetter triggerRebuild;

          await tester.pumpWidget(
            CupertinoApp(
              home: StatefulBuilder(
                builder: (context, setState) {
                  triggerRebuild = setState;
                  return Stack(
                    children: <Widget>[
                      ParkingSpotDetails(
                        key: ValueKey<int>(rebuildCount),
                        parkingSpot: testSpot,
                        analyticsService: analytics,
                      ),
                    ],
                  );
                },
              ),
            ),
          );

          for (var i = 0; i < 4; i++) {
            triggerRebuild(() {
              rebuildCount++;
            });
            await tester.pump();
          }

          expect(
            sink.events.where((event) => event.name == 'parking_details'),
            isEmpty,
          );
        } finally {
          debugDefaultTargetPlatformOverride = null;
        }
      },
    );

    testWidgets(
      'emits navigation event once when tapping Navigate button on Android',
      (WidgetTester tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.android;
        try {
          final sink = _RecordingAnalyticsSink();
          final analytics = AnalyticsService(sinks: <AnalyticsSink>[sink]);

          await tester.pumpWidget(
            MaterialApp(
              home: ParkingSpotDetails(
                parkingSpot: testSpot,
                analyticsService: analytics,
              ),
            ),
          );
          await tester.pumpAndSettle();

          await tester.tap(find.text('Navigate'));
          await tester.pumpAndSettle();

          expect(
            sink.events.where((event) => event.name == 'parking_details'),
            isEmpty,
          );
          final navEvents =
              sink.events.where((event) => event.name == 'navigation').toList();
          expect(navEvents, hasLength(1));
          expect(navEvents.single.parameters, <String, Object>{
            'borough': 'Manhattan',
            'site_id': 'MN-101',
            'rack_type': 'Large Hoop',
          });
        } finally {
          debugDefaultTargetPlatformOverride = null;
        }
      },
    );
  });
}
