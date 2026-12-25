import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';

/// Community-reported status options for an NYC DOT bike rack.
enum SpotReportStatus {
  /// Rack is present and usable.
  stillThere('still_there', 'Still there', 'Still there'),

  /// Rack is bent, broken, leaning, or has loose bolts.
  damaged('damaged', 'Damaged / Loose', 'Damaged'),

  /// Rack appears removed or missing (e.g., sidewalk construction).
  missing('missing', 'Missing', 'Missing'),

  /// Rack is obstructed or unusable (e.g., abandoned bike, scaffolding).
  blocked('blocked', 'Blocked', 'Blocked');

  /// Wire identifier persisted in Firestore and analytics.
  final String wireValue;

  /// Full button/detail label shown to cyclists.
  final String label;

  /// Concise label used on compact status pills.
  final String shortLabel;

  const SpotReportStatus(this.wireValue, this.label, this.shortLabel);

  /// Whether this status indicates a problem that may merit a 311 DOT report.
  bool get isIssue => this != SpotReportStatus.stillThere;

  /// Human-readable issue line formatted into NYC DOT / 311 handoff text.
  String get dotIssueDescription => switch (this) {
    SpotReportStatus.stillThere => 'Bike rack status update',
    SpotReportStatus.damaged => 'Damaged, bent, or loose bike rack',
    SpotReportStatus.missing => 'Missing bike rack',
    SpotReportStatus.blocked => 'Blocked or obstructed bike rack',
  };

  /// Parses a Firestore wire value, returning `null` if unknown.
  static SpotReportStatus? fromWireValue(Object? raw) {
    if (raw is! String) return null;
    for (final value in SpotReportStatus.values) {
      if (value.wireValue == raw) return value;
    }
    return null;
  }
}

/// Aggregated consensus label stored in `spot_summaries/{siteId}`.
enum SpotConsensus {
  /// Recent votes indicate the rack is present and usable.
  verified('verified', 'Verified there'),

  /// Recent votes indicate the rack is missing or removed.
  missing('missing', 'Reported missing'),

  /// Recent votes indicate the rack is damaged or loose.
  damaged('damaged', 'Reported damaged'),

  /// Recent votes indicate the rack is blocked or obstructed.
  blocked('blocked', 'Reported blocked'),

  /// Insufficient or no votes yet.
  unknown('unknown', 'No reports yet');

  /// Wire value persisted in Firestore.
  final String wireValue;

  /// Accessible badge text summarizing consensus.
  final String label;

  const SpotConsensus(this.wireValue, this.label);

  /// Parses a consensus string, defaulting safely to [SpotConsensus.unknown].
  static SpotConsensus fromWireValue(Object? raw) {
    if (raw is String) {
      for (final value in SpotConsensus.values) {
        if (value.wireValue == raw) return value;
      }
    }
    return SpotConsensus.unknown;
  }
}

/// Allowed moderation flag reasons for community rack photos (Guideline 1.2).
enum PhotoFlagReason {
  /// Offensive, explicit, or inappropriate imagery.
  inappropriate('inappropriate', 'Inappropriate content'),

  /// Photo does not show a bicycle rack.
  notABikeRack('not_a_bike_rack', 'Not a bike rack'),

  /// Shows identifiable faces, license plates, or personal info.
  privacyPii('privacy_pii', 'Privacy / personal info'),

  /// Spam or promotional image.
  spam('spam', 'Spam or advertisement');

  /// Wire value persisted in Firestore.
  final String wireValue;

  /// Label displayed inside the flag-reason picker.
  final String label;

  const PhotoFlagReason(this.wireValue, this.label);
}

/// Aggregated community verification summary for a single rack `siteId`.
class SpotCommunitySummary {
  /// NYC DOT bike rack `site_id`.
  final String siteId;

  /// Total `still_there` votes.
  final int stillThereCount;

  /// Total `missing` votes.
  final int missingCount;

  /// Total `damaged` votes.
  final int damagedCount;

  /// Total `blocked` votes.
  final int blockedCount;

  /// Sum of all votes.
  final int totalVotes;

  /// Computed recent consensus.
  final SpotConsensus consensus;

  /// Latest timestamp of a `still_there` vote, if any.
  final DateTime? lastVerifiedAt;

  /// Storage path of the latest non-hidden community photo, if any.
  final String? latestPhotoPath;

  /// Author UID of the latest non-hidden community photo, if any.
  final String? latestPhotoUid;

  /// Upload timestamp of the latest non-hidden community photo, if any.
  final DateTime? latestPhotoUpdatedAt;

  /// Resolved HTTPS download URL for [latestPhotoPath], if loaded.
  final String? latestPhotoUrl;

  /// Creates a [SpotCommunitySummary].
  const SpotCommunitySummary({
    required this.siteId,
    this.stillThereCount = 0,
    this.missingCount = 0,
    this.damagedCount = 0,
    this.blockedCount = 0,
    this.totalVotes = 0,
    this.consensus = SpotConsensus.unknown,
    this.lastVerifiedAt,
    this.latestPhotoPath,
    this.latestPhotoUid,
    this.latestPhotoUpdatedAt,
    this.latestPhotoUrl,
  });

  /// Creates an empty summary for [siteId].
  factory SpotCommunitySummary.empty(String siteId) {
    return SpotCommunitySummary(siteId: siteId);
  }

  /// Parses a Firestore `spot_summaries/{siteId}` document map.
  factory SpotCommunitySummary.fromMap(
    String siteId,
    Map<String, dynamic> map, {
    String? latestPhotoUrl,
  }) {
    final still = _parseInt(map['stillThereCount']);
    final missing = _parseInt(map['missingCount']);
    final damaged = _parseInt(map['damagedCount']);
    final blocked = _parseInt(map['blockedCount']);
    final total = _parseInt(map['totalVotes']);
    final rawPath = map['latestPhotoPath'];
    final rawUid = map['latestPhotoUid'];
    final photoPath = rawPath is String && rawPath.trim().isNotEmpty
        ? rawPath.trim()
        : null;
    final photoUid = rawUid is String && rawUid.trim().isNotEmpty
        ? rawUid.trim()
        : null;

    return SpotCommunitySummary(
      siteId: siteId,
      stillThereCount: still,
      missingCount: missing,
      damagedCount: damaged,
      blockedCount: blocked,
      totalVotes: total > 0 ? total : (still + missing + damaged + blocked),
      consensus: SpotConsensus.fromWireValue(map['consensus']),
      lastVerifiedAt: _parseDateTime(map['lastVerifiedAt']),
      latestPhotoPath: photoPath,
      latestPhotoUid: photoUid,
      latestPhotoUpdatedAt: _parseDateTime(map['latestPhotoUpdatedAt']),
      latestPhotoUrl: photoPath == null ? null : latestPhotoUrl,
    );
  }

  /// Returns whether this summary has at least one vote to display.
  bool get hasReports => totalVotes > 0;

  /// Returns whether a non-hidden community photo reference exists.
  bool get hasPhoto =>
      latestPhotoPath != null &&
      latestPhotoPath!.isNotEmpty &&
      latestPhotoUrl != null &&
      latestPhotoUrl!.isNotEmpty;

  /// Count of votes for a specific [status].
  int countFor(SpotReportStatus status) => switch (status) {
    SpotReportStatus.stillThere => stillThereCount,
    SpotReportStatus.missing => missingCount,
    SpotReportStatus.damaged => damagedCount,
    SpotReportStatus.blocked => blockedCount,
  };

  /// Returns a copy with an optimistic vote applied immediately on-device.
  SpotCommunitySummary withOptimisticVote({
    required SpotReportStatus newStatus,
    SpotReportStatus? previousStatus,
    String? newPhotoPath,
    String? newPhotoUid,
    String? newPhotoUrl,
    DateTime? now,
  }) {
    var still = stillThereCount;
    var missing = missingCount;
    var damaged = damagedCount;
    var blocked = blockedCount;

    if (previousStatus != null) {
      switch (previousStatus) {
        case SpotReportStatus.stillThere:
          still = math.max(0, still - 1);
        case SpotReportStatus.missing:
          missing = math.max(0, missing - 1);
        case SpotReportStatus.damaged:
          damaged = math.max(0, damaged - 1);
        case SpotReportStatus.blocked:
          blocked = math.max(0, blocked - 1);
      }
    }

    switch (newStatus) {
      case SpotReportStatus.stillThere:
        still += 1;
      case SpotReportStatus.missing:
        missing += 1;
      case SpotReportStatus.damaged:
        damaged += 1;
      case SpotReportStatus.blocked:
        blocked += 1;
    }

    final total = still + missing + damaged + blocked;
    final issueTotal = missing + damaged + blocked;
    final SpotConsensus nextConsensus;
    if (total == 0) {
      nextConsensus = SpotConsensus.unknown;
    } else if (still > 0 && still >= issueTotal) {
      nextConsensus = SpotConsensus.verified;
    } else if (missing >= damaged && missing >= blocked) {
      nextConsensus = SpotConsensus.missing;
    } else if (damaged >= blocked) {
      nextConsensus = SpotConsensus.damaged;
    } else {
      nextConsensus = SpotConsensus.blocked;
    }

    final timestamp = (now ?? DateTime.now()).toUtc();
    return SpotCommunitySummary(
      siteId: siteId,
      stillThereCount: still,
      missingCount: missing,
      damagedCount: damaged,
      blockedCount: blocked,
      totalVotes: total,
      consensus: nextConsensus,
      lastVerifiedAt: newStatus == SpotReportStatus.stillThere
          ? timestamp
          : lastVerifiedAt,
      latestPhotoPath: newPhotoPath ?? latestPhotoPath,
      latestPhotoUid: newPhotoUid ?? latestPhotoUid,
      latestPhotoUpdatedAt: newPhotoPath != null
          ? timestamp
          : latestPhotoUpdatedAt,
      latestPhotoUrl: newPhotoUrl ?? latestPhotoUrl,
    );
  }

  /// Returns a copy with any displayed community photo cleared immediately.
  SpotCommunitySummary withPhotoHidden() {
    return SpotCommunitySummary(
      siteId: siteId,
      stillThereCount: stillThereCount,
      missingCount: missingCount,
      damagedCount: damagedCount,
      blockedCount: blockedCount,
      totalVotes: totalVotes,
      consensus: consensus,
      lastVerifiedAt: lastVerifiedAt,
      latestPhotoPath: null,
      latestPhotoUid: null,
      latestPhotoUpdatedAt: null,
      latestPhotoUrl: null,
    );
  }
}

/// The current signed-in user's own vote document for a rack `siteId`.
class UserSpotVote {
  /// NYC DOT rack `site_id`.
  final String siteId;

  /// Selected status vote.
  final SpotReportStatus status;

  /// Optional Storage path (`spot_photos/{siteId}/{uid}.jpg`) or empty string.
  final String photoPath;

  /// Whether a moderator or flag hid the user's photo.
  final bool photoHidden;

  /// Whether the user also tapped through to report this issue to NYC DOT.
  final bool dotReported;

  /// Timestamp of last update, if known.
  final DateTime? updatedAt;

  /// Creates a [UserSpotVote].
  const UserSpotVote({
    required this.siteId,
    required this.status,
    this.photoPath = '',
    this.photoHidden = false,
    this.dotReported = false,
    this.updatedAt,
  });

  /// Parses a Firestore `spot_reports/{siteId}/votes/{uid}` document map.
  static UserSpotVote? fromMap(String siteId, Map<String, dynamic> map) {
    final status = SpotReportStatus.fromWireValue(map['status']);
    if (status == null) return null;
    final rawPath = map['photoPath'];
    return UserSpotVote(
      siteId: siteId,
      status: status,
      photoPath: rawPath is String ? rawPath.trim() : '',
      photoHidden: map['photoHidden'] == true,
      dotReported: map['dotReported'] == true,
      updatedAt: _parseDateTime(map['updatedAt']),
    );
  }
}

/// Combined community summary + current user's vote for a rack.
class SpotCommunityState {
  /// Public aggregate summary for the spot.
  final SpotCommunitySummary summary;

  /// Current anonymous user's vote, if they have submitted one.
  final UserSpotVote? userVote;

  /// Creates a [SpotCommunityState].
  const SpotCommunityState({
    required this.summary,
    this.userVote,
  });

  /// Empty initial state for [siteId].
  factory SpotCommunityState.empty(String siteId) {
    return SpotCommunityState(summary: SpotCommunitySummary.empty(siteId));
  }
}

/// An open NYC 311 DOT Bike Rack ticket synced from `erm2-nwe9`.
class Nyc311Ticket {
  /// Official NYC 311 `unique_key` identifier.
  final String ticketId;

  /// ISO creation timestamp string from NYC Open Data.
  final String createdDate;

  /// Ticket descriptor (e.g. `Damaged/Bent/Loose/Leaning`).
  final String descriptor;

  /// Ticket status (e.g. `In Progress`, `Open`).
  final String status;

  /// Latest DOT resolution description, if available.
  final String resolutionDescription;

  /// Incident street address, if available.
  final String incidentAddress;

  /// NYC borough name, if available.
  final String borough;

  /// Latitude in WGS84.
  final double latitude;

  /// Longitude in WGS84.
  final double longitude;

  /// Creates an [Nyc311Ticket].
  const Nyc311Ticket({
    required this.ticketId,
    required this.createdDate,
    required this.descriptor,
    required this.status,
    required this.resolutionDescription,
    required this.incidentAddress,
    required this.borough,
    required this.latitude,
    required this.longitude,
  });

  /// Parses a normalized JSON entry from `/files/nyc_311_tickets.json`.
  static Nyc311Ticket? fromJson(Map<String, dynamic> json) {
    final id = (json['ticket_id'] ?? '').toString().trim();
    final lat = _parseDouble(json['latitude']);
    final lng = _parseDouble(json['longitude']);
    if (id.isEmpty || lat == null || lng == null) {
      return null;
    }
    return Nyc311Ticket(
      ticketId: id,
      createdDate: (json['created_date'] ?? '').toString().trim(),
      descriptor: (json['descriptor'] ?? 'Bike Rack Issue').toString().trim(),
      status: (json['status'] ?? 'Open').toString().trim(),
      resolutionDescription:
          (json['resolution_description'] ?? '').toString().trim(),
      incidentAddress: (json['incident_address'] ?? '').toString().trim(),
      borough: (json['borough'] ?? '').toString().trim(),
      latitude: lat,
      longitude: lng,
    );
  }

  /// Short `YYYY-MM-DD` label derived from [createdDate], or empty string.
  String get shortCreatedDate {
    if (createdDate.length >= 10) {
      return createdDate.substring(0, 10);
    }
    return createdDate;
  }

  /// Great-circle distance in meters to (`lat`, `lng`).
  double distanceMetersTo(double lat, double lng) {
    const earthRadiusMeters = 6371000.0;
    final dLat = _toRadians(lat - latitude);
    final dLng = _toRadians(lng - longitude);
    final a =
        math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(_toRadians(latitude)) *
            math.cos(_toRadians(lat)) *
            math.sin(dLng / 2) *
            math.sin(dLng / 2);
    final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return earthRadiusMeters * c;
  }

  static double _toRadians(double degrees) => degrees * math.pi / 180.0;
}

int _parseInt(Object? raw) {
  if (raw is int) return raw;
  if (raw is num) return raw.round();
  if (raw is String) return int.tryParse(raw.trim()) ?? 0;
  return 0;
}

double? _parseDouble(Object? raw) {
  if (raw is double) return raw;
  if (raw is num) return raw.toDouble();
  if (raw is String) return double.tryParse(raw.trim());
  return null;
}

DateTime? _parseDateTime(Object? raw) {
  if (raw is DateTime) return raw.toUtc();
  if (raw is Timestamp) return raw.toDate().toUtc();
  if (raw is String) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    return DateTime.tryParse(trimmed)?.toUtc();
  }
  return null;
}
