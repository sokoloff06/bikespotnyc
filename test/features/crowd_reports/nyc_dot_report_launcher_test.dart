import 'package:bikespotnyc/core/analytics/analytics_service.dart';
import 'package:bikespotnyc/core/models/parking_spot.dart';
import 'package:bikespotnyc/core/models/rack_type.dart';
import 'package:bikespotnyc/features/crowd_reports/models/spot_report_models.dart';
import 'package:bikespotnyc/features/crowd_reports/nyc_dot_report_launcher.dart';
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
  );

  test('formats concise NYC DOT report text and encodes SMS URI with %20', () {
    final text = NycDotReportLauncher.formatDotReportText(
      testSpot,
      issueStatus: SpotReportStatus.missing,
    );
    expect(text, contains('Missing bike rack'));
    expect(text, contains('Site ID: S.0032922'));
    expect(text, contains('400 W 17 Street'));
    expect(text, contains('40.74292, -74.00420'));

    final smsUri = NycDotReportLauncher.buildSmsUri(text);
    expect(smsUri.scheme, 'sms');
    expect(smsUri.path, '311692');
    expect(smsUri.query, contains('%20'));
    expect(smsUri.query, isNot(contains('+')));
  });

  test('copyAndOpen311Web copies details, launches KA-01072, and logs analytics', () async {
    final sink = _RecordingAnalyticsSink();
    final analytics = AnalyticsService(sinks: <AnalyticsSink>[sink]);
    String? copied;
    Uri? launched;

    final ok = await NycDotReportLauncher.copyAndOpen311Web(
      spot: testSpot,
      analytics: analytics,
      issueStatus: SpotReportStatus.damaged,
      clipboardWriter: (text) async => copied = text,
      launchUrlFn: (uri, mode) async {
        launched = uri;
        expect(mode, LaunchMode.externalApplication);
        return true;
      },
    );

    expect(ok, isTrue);
    expect(copied, contains('S.0032922'));
    expect(
      launched.toString(),
      'https://portal.311.nyc.gov/article/?kanumber=KA-01072',
    );
    expect(sink.events.single.$1, 'dot_311_handoff_opened');
    expect(sink.events.single.$2['channel'], 'web_311');
    expect(sink.events.single.$2['issue_status'], 'damaged');
  });

  test('open311Sms, call311, and copyReportOnly log correct channels', () async {
    final sink = _RecordingAnalyticsSink();
    final analytics = AnalyticsService(sinks: <AnalyticsSink>[sink]);
    final launchedUris = <Uri>[];

    await NycDotReportLauncher.open311Sms(
      spot: testSpot,
      analytics: analytics,
      issueStatus: SpotReportStatus.blocked,
      canLaunchUrlFn: (_) async => true,
      launchUrlFn: (uri, _) async {
        launchedUris.add(uri);
        return true;
      },
    );
    await NycDotReportLauncher.call311(
      spot: testSpot,
      analytics: analytics,
      canLaunchUrlFn: (_) async => true,
      launchUrlFn: (uri, _) async {
        launchedUris.add(uri);
        return true;
      },
    );
    await NycDotReportLauncher.copyReportOnly(
      spot: testSpot,
      analytics: analytics,
      clipboardWriter: (_) async {},
    );

    expect(launchedUris[0].scheme, 'sms');
    expect(launchedUris[1].toString(), 'tel:311');
    expect(
      sink.events.map((e) => e.$2['channel']).toList(),
      <String>['sms_311', 'call_311', 'copy_only'],
    );
  });
}
