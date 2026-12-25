import 'dart:typed_data';

import 'package:bikespotnyc/core/analytics/analytics_service.dart';
import 'package:bikespotnyc/core/models/parking_spot.dart';
import 'package:bikespotnyc/core/models/rack_type.dart';
import 'package:bikespotnyc/features/crowd_reports/crowd_report_service.dart';
import 'package:bikespotnyc/features/crowd_reports/models/spot_report_models.dart';
import 'package:flutter_test/flutter_test.dart';

class _RecordingAnalyticsSink implements AnalyticsSink {
  final List<(String, Map<String, Object>)> events =
      <(String, Map<String, Object>)>[];

  @override
  Future<void> logEvent(String name, Map<String, Object> parameters) async {
    events.add((name, Map<String, Object>.from(parameters)));
  }
}

class _FakeAuthAdapter implements CrowdAuthAdapter {
  _FakeAuthAdapter({this.uid = 'anon-user-1'});

  String? uid;
  int signInCalls = 0;

  @override
  String? get currentUid => uid;

  @override
  Future<String> ensureAnonymousUid() async {
    signInCalls++;
    uid ??= 'anon-user-1';
    return uid!;
  }
}

class _FakeFirestoreAdapter implements CrowdFirestoreAdapter {
  Map<String, dynamic>? summaryData;
  final Map<String, Map<String, dynamic>> votes =
      <String, Map<String, dynamic>>{};
  final List<Map<String, Object>> flags = <Map<String, Object>>[];
  bool shouldThrowOnRead = false;
  bool? lastIsUpdate;

  @override
  Future<Map<String, dynamic>?> getSummary(String siteId) async {
    if (shouldThrowOnRead) throw StateError('offline');
    return summaryData;
  }

  @override
  Future<Map<String, dynamic>?> getUserVote(String siteId, String uid) async {
    if (shouldThrowOnRead) throw StateError('offline');
    return votes['$siteId/$uid'];
  }

  @override
  Future<void> upsertVote({
    required String siteId,
    required String uid,
    required SpotReportStatus status,
    required String photoPath,
    required bool dotReported,
    required bool isUpdate,
    required bool existingPhotoHidden,
  }) async {
    lastIsUpdate = isUpdate;
    votes['$siteId/$uid'] = <String, dynamic>{
      'siteId': siteId,
      'uid': uid,
      'status': status.wireValue,
      'photoPath': photoPath,
      'photoHidden': existingPhotoHidden,
      'dotReported': dotReported,
    };
  }

  @override
  Future<void> createPhotoFlag({
    required String siteId,
    required String photoUid,
    required String reporterUid,
    required PhotoFlagReason reason,
  }) async {
    flags.add(<String, Object>{
      'siteId': siteId,
      'photoUid': photoUid,
      'reporterUid': reporterUid,
      'reason': reason.wireValue,
    });
  }
}

class _FakeStorageAdapter implements CrowdPhotoStorageAdapter {
  String? lastUploadedPath;
  Uint8List? lastUploadedBytes;

  @override
  Future<String> uploadJpeg({
    required String storagePath,
    required Uint8List bytes,
  }) async {
    lastUploadedPath = storagePath;
    lastUploadedBytes = bytes;
    return 'https://example.com/$storagePath';
  }

  @override
  Future<String?> getDownloadUrl(String storagePath) async {
    return 'https://example.com/$storagePath';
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
  );

  group('CrowdReportService', () {
    test('fetchSpotState degrades cleanly offline and caches results', () async {
      final firestore = _FakeFirestoreAdapter()
        ..summaryData = <String, dynamic>{
          'stillThereCount': 3,
          'missingCount': 0,
          'damagedCount': 1,
          'blockedCount': 0,
          'totalVotes': 4,
          'consensus': 'verified',
          'latestPhotoPath': 'spot_photos/S.0032922/u1.jpg',
          'latestPhotoUid': 'u1',
        };
      final auth = _FakeAuthAdapter(uid: null);
      final service = CrowdReportService(
        authAdapter: auth,
        firestoreAdapter: firestore,
        photoStorageAdapter: _FakeStorageAdapter(),
      );

      final loaded = await service.fetchSpotState(testSpot.siteId);
      expect(loaded.summary.consensus, SpotConsensus.verified);
      expect(loaded.summary.stillThereCount, 3);
      expect(
        loaded.summary.latestPhotoUrl,
        'https://example.com/spot_photos/S.0032922/u1.jpg',
      );
      expect(auth.signInCalls, 0);

      // Subsequent offline fetch returns cached data without throwing.
      firestore.shouldThrowOnRead = true;
      final cached = await service.fetchSpotState(
        testSpot.siteId,
        forceRefresh: true,
      );
      expect(cached.summary.stillThereCount, 3);

      // Unknown spot offline returns empty state safely.
      final empty = await service.fetchSpotState('S.UNKNOWN');
      expect(empty.summary.hasReports, isFalse);
      expect(empty.summary.consensus, SpotConsensus.unknown);
    });

    test(
      'submitReport validates photo size, signs in lazily, uploads JPEG, updates cache & logs event',
      () async {
        final sink = _RecordingAnalyticsSink();
        final analytics = AnalyticsService(sinks: <AnalyticsSink>[sink]);
        final auth = _FakeAuthAdapter(uid: null);
        final firestore = _FakeFirestoreAdapter();
        final storage = _FakeStorageAdapter();
        final service = CrowdReportService(
          analytics: analytics,
          authAdapter: auth,
          firestoreAdapter: firestore,
          photoStorageAdapter: storage,
        );

        // Oversized photo rejected before auth or network upload.
        expect(
          () => service.submitReport(
            spot: testSpot,
            status: SpotReportStatus.damaged,
            jpegBytes: Uint8List(CrowdReportService.maxPhotoBytes + 1),
          ),
          throwsArgumentError,
        );
        expect(auth.signInCalls, 0);

        // Valid vote + photo.
        final jpeg = Uint8List.fromList(<int>[0xFF, 0xD8, 0xFF, 0xD9]);
        final first = await service.submitReport(
          spot: testSpot,
          status: SpotReportStatus.damaged,
          jpegBytes: jpeg,
        );
        expect(auth.signInCalls, 1);
        expect(firestore.lastIsUpdate, isFalse);
        expect(
          storage.lastUploadedPath,
          'spot_photos/S.0032922/anon-user-1.jpg',
        );
        expect(first.summary.damagedCount, 1);
        expect(first.summary.consensus, SpotConsensus.damaged);
        expect(first.summary.hasPhoto, isTrue);
        expect(sink.events.single.$1, 'spot_report_submitted');
        expect(sink.events.single.$2['has_photo'], 'true');
        expect(sink.events.single.$2['status'], 'damaged');

        // Updating vote switches counts cleanly.
        final second = await service.submitReport(
          spot: testSpot,
          status: SpotReportStatus.stillThere,
        );
        expect(firestore.lastIsUpdate, isTrue);
        expect(second.summary.damagedCount, 0);
        expect(second.summary.stillThereCount, 1);
        expect(second.summary.consensus, SpotConsensus.verified);
      },
    );

    test(
      'flagPhoto records flag doc, hides photo optimistically, and logs analytics',
      () async {
        final sink = _RecordingAnalyticsSink();
        final analytics = AnalyticsService(sinks: <AnalyticsSink>[sink]);
        final auth = _FakeAuthAdapter(uid: 'reporter-9');
        final firestore = _FakeFirestoreAdapter()
          ..summaryData = <String, dynamic>{
            'stillThereCount': 1,
            'totalVotes': 1,
            'consensus': 'verified',
            'latestPhotoPath': 'spot_photos/S.0032922/author-1.jpg',
            'latestPhotoUid': 'author-1',
          };
        final service = CrowdReportService(
          analytics: analytics,
          authAdapter: auth,
          firestoreAdapter: firestore,
          photoStorageAdapter: _FakeStorageAdapter(),
        );

        final loaded = await service.fetchSpotState(testSpot.siteId);
        expect(loaded.summary.hasPhoto, isTrue);

        final afterFlag = await service.flagPhoto(
          siteId: testSpot.siteId,
          photoUid: 'author-1',
          reason: PhotoFlagReason.inappropriate,
        );
        expect(afterFlag.summary.hasPhoto, isFalse);
        expect(afterFlag.summary.latestPhotoPath, isNull);
        expect(firestore.flags, hasLength(1));
        expect(firestore.flags.single['reason'], 'inappropriate');
        expect(sink.events.single.$1, 'spot_photo_flagged');
        expect(sink.events.single.$2['reason'], 'inappropriate');
      },
    );
  });
}
