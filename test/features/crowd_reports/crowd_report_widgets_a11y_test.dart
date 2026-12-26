import 'package:bikespotnyc/core/analytics/analytics_service.dart';
import 'package:bikespotnyc/core/models/parking_spot.dart';
import 'package:bikespotnyc/core/models/rack_type.dart';
import 'package:bikespotnyc/features/crowd_reports/models/spot_report_models.dart';
import 'package:bikespotnyc/features/crowd_reports/widgets/nyc_dot_report_sheet.dart';
import 'package:bikespotnyc/features/crowd_reports/widgets/spot_community_status_section.dart';
import 'package:bikespotnyc/main.dart';
// ignore: deprecated_member_use
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _NoopAnalyticsSink implements AnalyticsSink {
  @override
  Future<void> logEvent(String name, Map<String, Object> parameters) async {}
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

  const sampleTicket = Nyc311Ticket(
    ticketId: '71582084',
    createdDate: '2026-12-23T11:37:04.000',
    descriptor: 'Damaged/Bent/Loose/Leaning',
    status: 'In Progress',
    resolutionDescription: 'DOT scheduled repair.',
    incidentAddress: '400 W 17 STREET',
    borough: 'MANHATTAN',
    latitude: 40.74292,
    longitude: -74.00420,
  );

  const sampleSummary = SpotCommunitySummary(
    siteId: 'S.0032922',
    stillThereCount: 2,
    damagedCount: 1,
    totalVotes: 3,
    consensus: SpotConsensus.verified,
    latestPhotoPath: 'spot_photos/S.0032922/u1.jpg',
    latestPhotoUid: 'u1',
    latestPhotoUrl: 'https://example.com/rack.jpg',
  );

  testWidgets('SpotCommunityStatusBadge hides when empty and displays icon+text when active', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: MyApp.buildMaterialTheme(Brightness.light),
        home: const Scaffold(
          body: Column(
            children: [
              SpotCommunityStatusBadge(
                summary: SpotCommunitySummary(siteId: 'S.EMPTY'),
              ),
              SpotCommunityStatusBadge(summary: sampleSummary),
              SpotCommunityStatusBadge(
                summary: sampleSummary,
                openTicket: sampleTicket,
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Verified there (2)'), findsOneWidget);
    expect(find.text('Open 311: Damaged/Bent/Loose/Leaning'), findsOneWidget);
  });

  testWidgets('SpotCommunityStatusSection triggers vote, photo flag picker, and DOT sheet callback', (
    WidgetTester tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    try {
      SpotReportStatus? tappedVote;
      PhotoFlagReason? flaggedReason;
      var dotOpened = 0;

      await tester.pumpWidget(
        MaterialApp(
          theme: MyApp.buildMaterialTheme(Brightness.light),
          home: Scaffold(
            body: SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: SpotCommunityStatusSection(
                  summary: sampleSummary,
                  userVote: const UserSpotVote(
                    siteId: 'S.0032922',
                    status: SpotReportStatus.damaged,
                  ),
                  openTicket: sampleTicket,
                  photoBuilder: (context, url) =>
                      const SizedBox(height: 80, child: ColoredBox(color: Colors.grey)),
                  onVoteSelected: (status) => tappedVote = status,
                  onAddPhotoPressed: () {},
                  onReportToDotPressed: () => dotOpened++,
                  onFlagPhoto: (reason) => flaggedReason = reason,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Help get this fixed — send details to NYC DOT (311).'),
        findsOneWidget,
      );

      await tester.tap(find.text('Missing'));
      await tester.pumpAndSettle();
      expect(tappedVote, SpotReportStatus.missing);

      await tester.ensureVisible(find.text('Report to NYC DOT (311)'));
      await tester.tap(find.text('Report to NYC DOT (311)'));
      await tester.pumpAndSettle();
      expect(dotOpened, 1);

      await tester.ensureVisible(find.text('Report photo'));
      await tester.tap(find.text('Report photo'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Inappropriate content'));
      await tester.pumpAndSettle();
      expect(flaggedReason, PhotoFlagReason.inappropriate);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('SpotCommunityStatusSection meets WCAG guidelines across Android/iOS light/dark at 2.0x @ 320x480', (
    WidgetTester tester,
  ) async {
    final configs = <(TargetPlatform, Brightness, AccessibilityGuideline)>[
      (TargetPlatform.android, Brightness.light, androidTapTargetGuideline),
      (TargetPlatform.android, Brightness.dark, androidTapTargetGuideline),
      (TargetPlatform.iOS, Brightness.light, iOSTapTargetGuideline),
      (TargetPlatform.iOS, Brightness.dark, iOSTapTargetGuideline),
    ];

    for (final (platform, brightness, tapGuideline) in configs) {
      final semanticsHandle = tester.ensureSemantics();
      debugDefaultTargetPlatformOverride = platform;
      tester.view.physicalSize = const Size(320, 480);
      tester.view.devicePixelRatio = 1.0;
      try {
        final content = SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: SpotCommunityStatusSection(
            summary: sampleSummary,
            userVote: const UserSpotVote(
              siteId: 'S.0032922',
              status: SpotReportStatus.damaged,
            ),
            openTicket: sampleTicket,
            feedbackMessage: 'Saved: Damaged / Loose.',
            photoBuilder: (context, url) =>
                const SizedBox(height: 60, child: ColoredBox(color: Colors.grey)),
            onVoteSelected: (_) {},
            onAddPhotoPressed: () {},
            onReportToDotPressed: () {},
            onFlagPhoto: (_) {},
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
                  home: CupertinoPageScaffold(child: SafeArea(child: content)),
                )
              : MaterialApp(
                  theme: MyApp.buildMaterialTheme(brightness),
                  builder: (context, child) => MediaQuery(
                    data: MediaQuery.of(
                      context,
                    ).copyWith(textScaler: const TextScaler.linear(2.0)),
                    child: child!,
                  ),
                  home: Scaffold(body: SafeArea(child: content)),
                ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        await expectLater(tester, meetsGuideline(tapGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await expectLater(tester, meetsGuideline(textContrastGuideline));
      } finally {
        tester.view.reset();
        debugDefaultTargetPlatformOverride = null;
        semanticsHandle.dispose();
      }
    }
  });

  testWidgets('NycDotReportSheet meets WCAG guidelines across Android/iOS light/dark at 2.0x @ 320x480', (
    WidgetTester tester,
  ) async {
    final analytics = AnalyticsService(
      sinks: <AnalyticsSink>[_NoopAnalyticsSink()],
    );
    final configs = <(TargetPlatform, Brightness, AccessibilityGuideline)>[
      (TargetPlatform.android, Brightness.light, androidTapTargetGuideline),
      (TargetPlatform.android, Brightness.dark, androidTapTargetGuideline),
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
          child: NycDotReportSheet(
            spot: testSpot,
            analytics: analytics,
            issueStatus: SpotReportStatus.missing,
            onClose: () {},
            clipboardWriter: (_) async {},
            launchUrlFn: (_, _) async => true,
            canLaunchUrlFn: (_) async => true,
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
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await expectLater(tester, meetsGuideline(textContrastGuideline));
      } finally {
        tester.view.reset();
        debugDefaultTargetPlatformOverride = null;
        semanticsHandle.dispose();
      }
    }
  });
}
