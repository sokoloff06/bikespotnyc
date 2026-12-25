import 'dart:convert';
import 'dart:io';

import 'package:bikespotnyc/features/crowd_reports/nyc_311_tickets_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeRemoteTickets implements RemoteNyc311TicketsDataSource {
  _FakeRemoteTickets({this.updated, this.payload});

  DateTime? updated;
  String? payload;
  bool shouldFail = false;
  int downloadCalls = 0;

  @override
  Future<DateTime?> getRemoteUpdatedTimestamp() async {
    if (shouldFail) throw const SocketException('offline');
    return updated;
  }

  @override
  Future<void> downloadToFile(File destination) async {
    if (shouldFail) throw const SocketException('offline');
    downloadCalls++;
    await destination.writeAsString(payload ?? '{}', flush: true);
  }
}

void main() {
  late Directory tempDir;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tempDir = await Directory.systemTemp.createTemp('nyc_311_repo_test_');
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  final samplePayload = jsonEncode(<String, dynamic>{
    'generated_at': '2026-12-25T15:00:00Z',
    'count': 2,
    'tickets': <Map<String, dynamic>>[
      <String, dynamic>{
        'ticket_id': '71582084',
        'created_date': '2026-12-23T11:37:04.000',
        'descriptor': 'Damaged/Bent/Loose/Leaning',
        'status': 'In Progress',
        'resolution_description': 'Scheduled for repair.',
        'incident_address': '247 WEST 46 STREET',
        'borough': 'MANHATTAN',
        'latitude': 40.759227,
        'longitude': -73.986572,
      },
      <String, dynamic>{
        'ticket_id': '71566966',
        'created_date': '2026-12-22T20:04:59.000',
        'descriptor': 'Abandoned Bike',
        'status': 'In Progress',
        'resolution_description': 'Will inspect.',
        'incident_address': '99 AVENUE B',
        'borough': 'MANHATTAN',
        'latitude': 40.724728,
        'longitude': -73.981449,
      },
    ],
  });

  test('syncs atomically, skips unchanged timestamp, and finds nearby tickets', () async {
    final ts = DateTime.utc(2026, 12, 25, 15, 0);
    final remote = _FakeRemoteTickets(updated: ts, payload: samplePayload);
    final repo = Nyc311TicketsRepository(
      supportDirProvider: () async => tempDir,
      remoteDataSource: remote,
    );

    final updated = await repo.syncInBackground();
    expect(updated, isTrue);
    expect(remote.downloadCalls, 1);
    expect(repo.cachedTickets, hasLength(2));

    final nearby = repo.findNearbyTickets(40.75924, -73.98658);
    expect(nearby, hasLength(1));
    expect(nearby.single.ticketId, '71582084');
    expect(nearby.single.shortCreatedDate, '2026-12-23');

    final skipped = await repo.syncInBackground();
    expect(skipped, isFalse);
    expect(remote.downloadCalls, 1);
  });

  test('preserves cached file on offline failure and handles corrupt JSON', () async {
    final remote = _FakeRemoteTickets(
      updated: DateTime.utc(2026, 12, 25, 15, 0),
      payload: samplePayload,
    );
    final repo = Nyc311TicketsRepository(
      supportDirProvider: () async => tempDir,
      remoteDataSource: remote,
    );

    expect(await repo.syncInBackground(), isTrue);
    remote.shouldFail = true;
    expect(await repo.syncInBackground(), isFalse);
    expect(repo.cachedTickets, hasLength(2));

    expect(Nyc311TicketsRepository.parseTicketsJson('{bad json'), isEmpty);
  });
}
