import 'dart:async';

import 'package:bikespotnyc/core/analytics/analytics_service.dart';
import 'package:bikespotnyc/core/models/parking_spot.dart';
import 'package:bikespotnyc/features/crowd_reports/models/spot_report_models.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';

/// Auth adapter for lazy Anonymous Sign-In on first community write.
abstract interface class CrowdAuthAdapter {
  /// Returns the current UID without prompting network auth, or `null`.
  String? get currentUid;

  /// Returns the current UID, signing in anonymously if needed.
  Future<String> ensureAnonymousUid();
}

/// Firestore adapter isolating SDK calls for unit testing.
abstract interface class CrowdFirestoreAdapter {
  /// Reads `spot_summaries/{siteId}`, returning `null` if absent.
  Future<Map<String, dynamic>?> getSummary(String siteId);

  /// Reads `spot_reports/{siteId}/votes/{uid}`, returning `null` if absent.
  Future<Map<String, dynamic>?> getUserVote(String siteId, String uid);

  /// Creates or updates `spot_reports/{siteId}/votes/{uid}`.
  Future<void> upsertVote({
    required String siteId,
    required String uid,
    required SpotReportStatus status,
    required String photoPath,
    required bool dotReported,
    required bool isUpdate,
    required bool existingPhotoHidden,
  });

  /// Creates an immutable photo flag document.
  Future<void> createPhotoFlag({
    required String siteId,
    required String photoUid,
    required String reporterUid,
    required PhotoFlagReason reason,
  });
}

/// Cloud Storage adapter for optional rack photos.
abstract interface class CrowdPhotoStorageAdapter {
  /// Uploads JPEG bytes to [storagePath] and returns the HTTPS download URL.
  Future<String> uploadJpeg({
    required String storagePath,
    required Uint8List bytes,
  });

  /// Resolves an HTTPS download URL for [storagePath], or `null` on failure.
  Future<String?> getDownloadUrl(String storagePath);
}

/// Default Firebase Auth implementation using lazy Anonymous Auth.
class FirebaseCrowdAuthAdapter implements CrowdAuthAdapter {
  /// Creates a [FirebaseCrowdAuthAdapter].
  FirebaseCrowdAuthAdapter({FirebaseAuth? auth}) : _auth = auth;

  final FirebaseAuth? _auth;

  FirebaseAuth get _resolved => _auth ?? FirebaseAuth.instance;

  @override
  String? get currentUid {
    try {
      return _resolved.currentUser?.uid;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<String> ensureAnonymousUid() async {
    final existing = _resolved.currentUser?.uid;
    if (existing != null && existing.isNotEmpty) {
      return existing;
    }
    final credential = await _resolved.signInAnonymously();
    final uid = credential.user?.uid;
    if (uid == null || uid.isEmpty) {
      throw StateError('Anonymous sign-in returned no user UID.');
    }
    return uid;
  }
}

/// Default Cloud Firestore implementation matching `firestore.rules`.
class FirebaseCrowdFirestoreAdapter implements CrowdFirestoreAdapter {
  /// Creates a [FirebaseCrowdFirestoreAdapter].
  FirebaseCrowdFirestoreAdapter({FirebaseFirestore? firestore})
    : _firestore = firestore;

  final FirebaseFirestore? _firestore;

  FirebaseFirestore get _db => _firestore ?? FirebaseFirestore.instance;

  @override
  Future<Map<String, dynamic>?> getSummary(String siteId) async {
    final doc = await _db.collection('spot_summaries').doc(siteId).get();
    return doc.exists ? doc.data() : null;
  }

  @override
  Future<Map<String, dynamic>?> getUserVote(String siteId, String uid) async {
    final doc = await _db
        .collection('spot_reports')
        .doc(siteId)
        .collection('votes')
        .doc(uid)
        .get();
    return doc.exists ? doc.data() : null;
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
    final ref = _db
        .collection('spot_reports')
        .doc(siteId)
        .collection('votes')
        .doc(uid);

    if (isUpdate) {
      await ref.update(<String, Object>{
        'siteId': siteId,
        'uid': uid,
        'status': status.wireValue,
        'updatedAt': FieldValue.serverTimestamp(),
        'photoPath': photoPath,
        'photoHidden': existingPhotoHidden,
        'dotReported': dotReported,
      });
    } else {
      await ref.set(<String, Object>{
        'siteId': siteId,
        'uid': uid,
        'status': status.wireValue,
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
        'photoPath': photoPath,
        'photoHidden': false,
        'dotReported': dotReported,
      });
    }
  }

  @override
  Future<void> createPhotoFlag({
    required String siteId,
    required String photoUid,
    required String reporterUid,
    required PhotoFlagReason reason,
  }) async {
    final photoKey = '${siteId}__$photoUid';
    await _db
        .collection('photo_flags')
        .doc(photoKey)
        .collection('flags')
        .doc(reporterUid)
        .set(<String, Object>{
          'siteId': siteId,
          'photoUid': photoUid,
          'reporterUid': reporterUid,
          'reason': reason.wireValue,
          'createdAt': FieldValue.serverTimestamp(),
        });
  }
}

/// Default Cloud Storage implementation for rack photos (`<= 2 MiB` JPEG).
class FirebaseCrowdPhotoStorageAdapter implements CrowdPhotoStorageAdapter {
  /// Creates a [FirebaseCrowdPhotoStorageAdapter].
  FirebaseCrowdPhotoStorageAdapter({FirebaseStorage? storage})
    : _storage = storage;

  final FirebaseStorage? _storage;

  FirebaseStorage get _resolved => _storage ?? FirebaseStorage.instance;

  @override
  Future<String> uploadJpeg({
    required String storagePath,
    required Uint8List bytes,
  }) async {
    final ref = _resolved.ref(storagePath);
    await ref.putData(bytes, SettableMetadata(contentType: 'image/jpeg'));
    return ref.getDownloadURL();
  }

  @override
  Future<String?> getDownloadUrl(String storagePath) async {
    try {
      return await _resolved.ref(storagePath).getDownloadURL();
    } catch (_) {
      return null;
    }
  }
}

class _CachedSpotState {
  final SpotCommunityState state;
  final DateTime fetchedAt;

  const _CachedSpotState({required this.state, required this.fetchedAt});
}

/// Service orchestrating crowd bike rack reports, optional photos, and
/// App Store Guideline 1.2 photo flagging with offline-safe caching.
class CrowdReportService {
  /// Maximum allowed uploaded JPEG size (`2 MiB`, matching `storage.rules`).
  static const int maxPhotoBytes = 2 * 1024 * 1024;

  /// Cache TTL for community spot summaries in memory.
  static const Duration cacheTtl = Duration(minutes: 5);

  /// Creates a [CrowdReportService].
  CrowdReportService({
    AnalyticsService? analytics,
    CrowdAuthAdapter? authAdapter,
    CrowdFirestoreAdapter? firestoreAdapter,
    CrowdPhotoStorageAdapter? photoStorageAdapter,
    DateTime Function()? clock,
  }) : _analytics = analytics,
       _auth = authAdapter ?? FirebaseCrowdAuthAdapter(),
       _firestore = firestoreAdapter ?? FirebaseCrowdFirestoreAdapter(),
       _storage = photoStorageAdapter ?? FirebaseCrowdPhotoStorageAdapter(),
       _clock = clock ?? DateTime.now;

  final AnalyticsService? _analytics;
  final CrowdAuthAdapter _auth;
  final CrowdFirestoreAdapter _firestore;
  final CrowdPhotoStorageAdapter _storage;
  final DateTime Function() _clock;

  final Map<String, _CachedSpotState> _cache = <String, _CachedSpotState>{};

  /// Returns cached state immediately if available, or `null` on miss.
  SpotCommunityState? peekCachedState(String siteId) => _cache[siteId]?.state;

  /// Fetches summary + current user's vote for [siteId]. Never throws.
  Future<SpotCommunityState> fetchSpotState(
    String siteId, {
    bool forceRefresh = false,
  }) async {
    final now = _clock();
    final cached = _cache[siteId];
    if (!forceRefresh &&
        cached != null &&
        now.difference(cached.fetchedAt) < cacheTtl) {
      return cached.state;
    }

    try {
      final summaryMap = await _firestore.getSummary(siteId);
      SpotCommunitySummary summary;
      if (summaryMap != null) {
        final rawPhotoPath = summaryMap['latestPhotoPath'];
        String? photoUrl;
        if (rawPhotoPath is String && rawPhotoPath.trim().isNotEmpty) {
          photoUrl = await _storage.getDownloadUrl(rawPhotoPath.trim());
        }
        summary = SpotCommunitySummary.fromMap(
          siteId,
          summaryMap,
          latestPhotoUrl: photoUrl,
        );
      } else {
        summary = SpotCommunitySummary.empty(siteId);
      }

      UserSpotVote? userVote;
      final uid = _auth.currentUid;
      if (uid != null && uid.isNotEmpty) {
        final voteMap = await _firestore.getUserVote(siteId, uid);
        if (voteMap != null) {
          userVote = UserSpotVote.fromMap(siteId, voteMap);
        }
      }

      final state = SpotCommunityState(summary: summary, userVote: userVote);
      _cache[siteId] = _CachedSpotState(state: state, fetchedAt: now);
      return state;
    } catch (error) {
      debugPrint('Failed to fetch crowd state for $siteId: $error');
      return cached?.state ?? SpotCommunityState.empty(siteId);
    }
  }

  /// Submits or updates the user's status report (and optional JPEG photo).
  Future<SpotCommunityState> submitReport({
    required ParkingSpot spot,
    required SpotReportStatus status,
    Uint8List? jpegBytes,
    bool dotReported = false,
  }) async {
    if (jpegBytes != null && jpegBytes.length > maxPhotoBytes) {
      throw ArgumentError(
        'Photo exceeds the 2 MB limit. Please choose a smaller image.',
      );
    }

    final uid = await _auth.ensureAnonymousUid();
    final previousState = _cache[spot.siteId]?.state;
    UserSpotVote? existingVote = previousState?.userVote;
    if (existingVote == null) {
      try {
        final existingMap = await _firestore.getUserVote(spot.siteId, uid);
        if (existingMap != null) {
          existingVote = UserSpotVote.fromMap(spot.siteId, existingMap);
        }
      } catch (_) {}
    }

    var photoPath = existingVote?.photoPath ?? '';
    String? uploadedUrl;
    if (jpegBytes != null) {
      photoPath = 'spot_photos/${spot.siteId}/$uid.jpg';
      uploadedUrl = await _storage.uploadJpeg(
        storagePath: photoPath,
        bytes: jpegBytes,
      );
    }

    final isUpdate = existingVote != null;
    await _firestore.upsertVote(
      siteId: spot.siteId,
      uid: uid,
      status: status,
      photoPath: photoPath,
      dotReported: dotReported || (existingVote?.dotReported ?? false),
      isUpdate: isUpdate,
      existingPhotoHidden: existingVote?.photoHidden ?? false,
    );

    final now = _clock().toUtc();
    final baseSummary =
        previousState?.summary ?? SpotCommunitySummary.empty(spot.siteId);
    final updatedSummary = baseSummary.withOptimisticVote(
      newStatus: status,
      previousStatus: existingVote?.status,
      newPhotoPath: uploadedUrl != null ? photoPath : null,
      newPhotoUid: uploadedUrl != null ? uid : null,
      newPhotoUrl: uploadedUrl,
      now: now,
    );
    final updatedVote = UserSpotVote(
      siteId: spot.siteId,
      status: status,
      photoPath: photoPath,
      photoHidden: existingVote?.photoHidden ?? false,
      dotReported: dotReported || (existingVote?.dotReported ?? false),
      updatedAt: now,
    );
    final nextState = SpotCommunityState(
      summary: updatedSummary,
      userVote: updatedVote,
    );
    _cache[spot.siteId] = _CachedSpotState(state: nextState, fetchedAt: now);

    final analytics = _analytics;
    if (analytics != null) {
      unawaited(
        analytics.logSpotReportSubmitted(
          spot,
          status: status.wireValue,
          hasPhoto: jpegBytes != null,
        ),
      );
    }
    return nextState;
  }

  /// Flags a community rack photo for immediate moderation & removal.
  Future<SpotCommunityState> flagPhoto({
    required String siteId,
    required String photoUid,
    required PhotoFlagReason reason,
  }) async {
    final reporterUid = await _auth.ensureAnonymousUid();
    await _firestore.createPhotoFlag(
      siteId: siteId,
      photoUid: photoUid,
      reporterUid: reporterUid,
      reason: reason,
    );

    final now = _clock();
    final existing = _cache[siteId]?.state ?? SpotCommunityState.empty(siteId);
    final nextState = SpotCommunityState(
      summary: existing.summary.withPhotoHidden(),
      userVote: existing.userVote,
    );
    _cache[siteId] = _CachedSpotState(state: nextState, fetchedAt: now);

    final analytics = _analytics;
    if (analytics != null) {
      unawaited(
        analytics.logSpotPhotoFlagged(
          siteId: siteId,
          reason: reason.wireValue,
        ),
      );
    }
    return nextState;
  }
}
