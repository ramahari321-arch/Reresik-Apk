import 'dart:async';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';

import 'cleanup_review.dart';
import 'report.dart';
import 'report_photo_client.dart';
import 'work_party_action.dart';
import 'fundraising_action.dart';
import '../fundraising/fundraising_listing.dart';
import '../notification/app_notification.dart';
import '../notification/push_event_client.dart';

const _pageSize = 20;
const _server = GetOptions(source: Source.server);

class FirebaseReportRepository
    implements
        ReportRepository,
        CleanupReviewRepository,
        CleanupDecisionReader {
  const FirebaseReportRepository(this._firestore, this._photos, {this.events});

  final FirebaseFirestore _firestore;
  final ReportPhotoClient _photos;
  final PushEventClient? events;

  CollectionReference<Map<String, dynamic>> get _reports =>
      _firestore.collection('reports');

  @override
  Future<({List<PendingCleanup> items, ReportCursor? next})>
  listPendingCleanup({ReportCursor? after}) async {
    if (!_photos.isConfigured) throw const ReportPhotoUnavailable();
    var query = _reports
        .where('status', isEqualTo: awaitingVerificationStatus)
        .orderBy('cleanupEvidence.submittedAt')
        .limit(_pageSize + 1);
    // Firestore appends ascending document ID to this order and snapshot cursor.
    if (after != null) {
      query = query.startAfterDocument((after as _CleanupQueueCursor).document);
    }
    final page = await query.get(_server);
    if (page.metadata.isFromCache ||
        page.metadata.hasPendingWrites ||
        page.docs.any(
          (document) =>
              document.metadata.isFromCache ||
              document.metadata.hasPendingWrites,
        )) {
      throw const ReportFailure('Antrean belum dikonfirmasi server.');
    }
    final displayed = page.docs.take(_pageSize).toList(growable: false);
    return (
      items: displayed.map(_pendingCleanup).toList(growable: false),
      next: page.docs.length > _pageSize
          ? _CleanupQueueCursor(displayed.last)
          : null,
    );
  }

  PendingCleanup _pendingCleanup(
    DocumentSnapshot<Map<String, dynamic>> document,
  ) => (
    ownerUid: document.data()!['uid'] as String,
    report: _savedReport(document),
  );

  @override
  Future<PendingCleanup?> getPendingCleanup(String reportId) async {
    final document = await _readConfirmedReport(reportId);
    return document.data()?['status'] == awaitingVerificationStatus
        ? _pendingCleanup(document)
        : null;
  }

  @override
  Future<bool> decideCleanup(
    String adminUid,
    PendingCleanup item,
    CleanupReviewIntent intent, {
    required bool Function() isCurrent,
  }) async {
    const expired = ReportFailure('Sesi admin berubah.');
    if (!isCurrent()) throw expired;
    if (!_photos.isConfigured) throw const ReportPhotoUnavailable();
    if (adminUid == item.ownerUid) {
      throw const ReportFailure('Admin tidak dapat menilai laporan sendiri.');
    }
    final evidence = item.report.cleanupEvidence!;
    final id = item.report.id;
    final attempt = cleanupAttemptId(item.ownerUid, id, evidence.photoPath);
    final report = _reports.doc(id);
    final receipt = _reviewRef(id, attempt);
    final decisionFields = {
      'decision': intent.decision.name,
      'note': intent.note,
      'adminUid': adminUid,
    };
    bool matchesEvidence(Object? value) {
      if (value is! Map || value.length != 5) return false;
      final captured = value['capturedAt'];
      final submitted = value['submittedAt'];
      return value['photoPath'] == evidence.photoPath &&
          captured is Timestamp &&
          captured.toDate() == evidence.capturedAt &&
          submitted is Timestamp &&
          submitted.toDate() == evidence.submittedAt &&
          value['distanceMeters'] == evidence.distanceMeters &&
          value['accuracyMeters'] == evidence.accuracyMeters;
    }

    bool matchesReceipt(Map<String, dynamic> data) =>
        data.length == 5 &&
        _matchesFields(data, decisionFields) &&
        data['decidedAt'] is Timestamp &&
        matchesEvidence(data['evidence']);

    try {
      final result = await _firestore.runTransaction<bool>((transaction) async {
        final prior = (await transaction.get(receipt)).data();
        if (!isCurrent()) throw expired;
        if (prior != null) return matchesReceipt(prior);
        final current = (await transaction.get(report)).data();
        if (!isCurrent()) throw expired;
        final currentEvidence = current?['cleanupEvidence'];
        if (current?['uid'] != item.ownerUid ||
            current?['status'] != awaitingVerificationStatus ||
            !matchesEvidence(currentEvidence)) {
          return false;
        }
        transaction.update(report, {
          'status': intent.decision == CleanupDecision.approved
              ? cleanupCompletedStatus
              : cleanupRejectedStatus,
        });
        transaction.set(receipt, {
          ...decisionFields,
          'evidence': currentEvidence,
          'decidedAt': FieldValue.serverTimestamp(),
        });
        return true;
      }, maxAttempts: 1);
      if (!isCurrent()) throw expired;
      if (result) unawaited(events?.reviewed(adminUid, id, attempt));
      return result;
    } catch (_) {
      if (!isCurrent()) throw expired;
      final confirmed = (await _readConfirmed(receipt)).data();
      if (!isCurrent()) throw expired;
      if (confirmed == null) rethrow;
      final saved = matchesReceipt(confirmed);
      if (saved) unawaited(events?.reviewed(adminUid, id, attempt));
      return saved;
    }
  }

  @override
  String newId(String uid) => '${uid}_${_reports.doc().id}';

  @override
  String newEvidenceAttemptId() => _reports.doc().id;

  @override
  Future<ReportPage> listOwn(String uid, {ReportCursor? after}) async {
    var query = _reports
        .where('uid', isEqualTo: uid)
        .orderBy('createdAt', descending: true)
        .limit(_pageSize + 1);
    if (after != null) {
      final cursor = after as _FirestoreReportCursor;
      if (cursor.uid != uid) throw const ReportFailure('Kursor tidak valid.');
      // The snapshot cursor includes both the timestamp and document ID.
      query = query.startAfterDocument(cursor.document);
    }
    final documents = (await query.get(_server)).docs;
    return ReportPage(
      documents.take(_pageSize).map(_savedReport).toList(growable: false),
      next: documents.length > _pageSize
          ? _FirestoreReportCursor(uid, documents[_pageSize - 1])
          : null,
    );
  }

  @override
  Future<SavedReport?> getOwn(String uid, String id) async {
    final document = await _readConfirmedReport(id);
    if (document.data()?['uid'] != uid) return null;
    return _ownerReport(uid, document);
  }

  @override
  Future<WorkPartyResult> startWorkParty(
    String uid,
    String id,
    WorkPartyAction action,
  ) async {
    const rejected = WorkPartyRejection(
      'Aksi ditolak. Periksa jadwal dan waktu perangkat, lalu coba lagi.',
    );
    final report = _reports.doc(id);
    final requested = _workPartyFields(action);
    try {
      WorkPartyResult? result;
      // Keep retries explicit so a later denial cannot mask an uncertain commit.
      await _firestore.runTransaction<void>((transaction) async {
        final document = await transaction.get(report);
        result = _existingWorkParty(document, uid, requested);
        if (result != null) return;
        final data = document.data();
        if (data == null ||
            data['uid'] != uid ||
            data['status'] != reportedStatus) {
          return;
        }

        transaction.update(report, {
          'status': actionInProgressStatus,
          'action': requested,
        });
        result = (
          report: _savedReport(document, committedAction: action),
          conflict: false,
        );
      }, maxAttempts: 1);
      // The result is available only after the transaction is acknowledged.
      if (result == null) {
        throw const WorkPartyRejection('Laporan tidak dapat memulai aksi.');
      }
      return result!;
    } on FirebaseException catch (error) {
      final definiteDenial =
          error.code == 'permission-denied' || error.code == 'invalid-argument';
      if (!definiteDenial &&
          error.code != 'aborted' &&
          error.code != 'failed-precondition') {
        rethrow;
      }
      // A competing write can win before the transaction reports its error.
      final existing = await checkWorkParty(uid, id, action);
      if (existing != null) return existing;
      if (!definiteDenial) rethrow;
      throw rejected;
    }
  }

  @override
  Future<WorkPartyResult?> checkWorkParty(
    String uid,
    String id,
    WorkPartyAction action,
  ) async => _existingWorkParty(
    await _readConfirmedReport(id),
    uid,
    _workPartyFields(action),
  );

  @override
  Future<FundraisingResult> startFundraising(
    String uid,
    String id,
    FundraisingAction action,
  ) async {
    if (!isValidFundraisingAction(action, DateTime.now().toUtc())) {
      throw const FundraisingRejection('Rincian galang dana tidak valid.');
    }
    final report = _reports.doc(id);
    final requested = _fundraisingFields(action);
    try {
      FundraisingResult? result;
      await _firestore.runTransaction<void>((transaction) async {
        final document = await transaction.get(report);
        result = _existingFundraising(document, uid, requested);
        if (result != null) return;
        final data = document.data();
        if (data == null ||
            data['uid'] != uid ||
            data['status'] != reportedStatus) {
          return;
        }
        transaction.update(report, {
          'status': actionInProgressStatus,
          'action': requested,
        });
        result = (
          report: _savedReport(document, committedFundraising: action),
          conflict: false,
        );
      }, maxAttempts: 1);
      if (result == null) {
        throw const FundraisingRejection('Laporan tidak dapat memulai aksi.');
      }
      return result!;
    } on FirebaseException catch (error) {
      final definiteDenial =
          error.code == 'permission-denied' || error.code == 'invalid-argument';
      if (!definiteDenial &&
          error.code != 'aborted' &&
          error.code != 'failed-precondition') {
        rethrow;
      }
      final existing = await checkFundraising(uid, id, action);
      if (existing != null) return existing;
      if (!definiteDenial) rethrow;
      throw const FundraisingRejection('Aksi galang dana ditolak.');
    }
  }

  @override
  Future<FundraisingResult?> checkFundraising(
    String uid,
    String id,
    FundraisingAction action,
  ) async => _existingFundraising(
    await _readConfirmedReport(id),
    uid,
    _fundraisingFields(action),
  );

  Future<DocumentSnapshot<Map<String, dynamic>>> _readConfirmedReport(
    String id,
  ) => _readConfirmed(_reports.doc(id));

  Future<DocumentSnapshot<Map<String, dynamic>>> _readConfirmed(
    DocumentReference<Map<String, dynamic>> reference,
  ) async {
    final document = await reference.get(_server);
    // Even a server snapshot can include unacknowledged local writes.
    if (document.metadata.isFromCache || document.metadata.hasPendingWrites) {
      throw const ReportFailure('Data laporan belum dikonfirmasi server.');
    }
    return document;
  }

  DocumentReference<Map<String, dynamic>> _reviewRef(
    String id,
    String attempt,
  ) => _firestore.doc('reports/$id/cleanupReviews/$attempt');

  @override
  Future<CleanupDecisionReceipt?> readDecision(
    String uid,
    SavedReport report,
  ) async {
    final attempt = cleanupAttemptId(
      uid,
      report.id,
      report.cleanupEvidence?.photoPath,
    );
    final data = (await _readConfirmed(_reviewRef(report.id, attempt))).data();
    final decidedAt = data?['decidedAt'];
    final note = data?['note'];
    if (decidedAt is! Timestamp || note is! String) return null;
    return (
      attemptId: attempt,
      approved: data!['decision'] == 'approved',
      note: note,
      decidedAt: decidedAt.toDate(),
    );
  }

  Future<SavedReport> _ownerReport(
    String uid,
    DocumentSnapshot<Map<String, dynamic>> document,
  ) async {
    if (document.data()?['status'] != cleanupRejectedStatus) {
      return _savedReport(document);
    }
    final evidence =
        document.data()!['cleanupEvidence'] as Map<String, dynamic>;
    final attempt = cleanupAttemptId(
      uid,
      document.id,
      evidence['photoPath'] as String,
    );
    final receipt = (await _readConfirmed(_reviewRef(document.id, attempt)))
        .data();
    if (receipt?['decision'] != 'rejected' ||
        !_matchesFields(receipt?['evidence'], evidence, exact: true) ||
        receipt?['note'] is! String ||
        receipt?['decidedAt'] is! Timestamp) {
      throw const ReportFailure('Penolakan bukti belum dikonfirmasi server.');
    }
    return _savedReport(
      document,
      rejection: (
        note: receipt!['note'] as String,
        decidedAt: (receipt['decidedAt'] as Timestamp).toDate(),
      ),
    );
  }

  bool _matchesFields(
    Object? value,
    Map<String, Object?> expected, {
    bool exact = false,
  }) =>
      value is Map &&
      (!exact || value.length == expected.length) &&
      expected.entries.every((field) => value[field.key] == field.value);

  Map<String, Object> _workPartyFields(WorkPartyAction action) => {
    'kind': WorkPartyAction.kind,
    'scheduledAt': Timestamp.fromDate(action.scheduledAt),
    'timeZone': action.timeZone.label,
    'meetingPoint': action.meetingPoint,
    'volunteerQuota': action.volunteerQuota,
  };

  Map<String, Object> _fundraisingFields(FundraisingAction action) => {
    'kind': FundraisingAction.kind,
    'targetRupiah': action.targetRupiah,
    'costBreakdown': action.costBreakdown
        .map(
          (cost) => {
            'description': cost.description,
            'amountRupiah': cost.amountRupiah,
          },
        )
        .toList(),
    'deadlineAt': Timestamp.fromDate(action.deadlineAt),
    'timeZone': action.timeZone.label,
  };

  FundraisingResult? _existingFundraising(
    DocumentSnapshot<Map<String, dynamic>> document,
    String uid,
    Map<String, Object> requested,
  ) {
    final data = document.data();
    if (data == null || data['uid'] != uid || data['action'] == null) {
      return null;
    }
    final report = _savedReport(document);
    final fields = data['action'];
    final matches =
        const {
          actionInProgressStatus,
          awaitingVerificationStatus,
          cleanupRejectedStatus,
          cleanupCompletedStatus,
        }.contains(report.status) &&
        fields is Map &&
        fields.length == requested.length &&
        requested.entries.every(
          (field) => field.key == 'costBreakdown'
              ? _sameFundraisingCosts(fields[field.key], field.value)
              : fields[field.key] == field.value,
        );
    return (report: report, conflict: !matches);
  }

  bool _sameFundraisingCosts(Object? actual, Object? expected) {
    if (actual is! List ||
        expected is! List ||
        actual.length != expected.length) {
      return false;
    }
    for (var i = 0; i < actual.length; i++) {
      if (actual[i] is! Map ||
          expected[i] is! Map ||
          !_matchesFields(
            actual[i],
            Map<String, Object?>.from(expected[i] as Map),
            exact: true,
          )) {
        return false;
      }
    }
    return true;
  }

  WorkPartyResult? _existingWorkParty(
    DocumentSnapshot<Map<String, dynamic>> document,
    String uid,
    Map<String, Object> requested,
  ) {
    final data = document.data();
    if (data == null || data['uid'] != uid || data['action'] == null) {
      return null;
    }
    final report = _savedReport(document);
    final fields = data['action'] as Map<String, dynamic>;
    final matches =
        const {
          actionInProgressStatus,
          awaitingVerificationStatus,
          cleanupRejectedStatus,
          cleanupCompletedStatus,
        }.contains(report.status) &&
        fields.length == requested.length &&
        requested.entries.every((field) => fields[field.key] == field.value);
    return (report: report, conflict: !matches);
  }

  @override
  Future<CleanupEvidenceResult> submitCleanupEvidence(
    String uid,
    String id,
    CleanupEvidenceDraft draft,
  ) async {
    final path = cleanupEvidencePhotoPath(uid, id, draft.attemptId);
    final fields = {
      'photoPath': path,
      'capturedAt': Timestamp.fromDate(draft.photo.capturedAt),
      'distanceMeters': draft.distanceMeters,
      'accuracyMeters': draft.accuracyMeters,
    };
    final bytes = draft.photo.jpeg;
    if (bytes.isEmpty ||
        bytes.length > reportPhotoByteLimit ||
        !draft.distanceMeters.isFinite ||
        draft.distanceMeters < 0 ||
        draft.distanceMeters > cleanupEvidenceMaxDistance ||
        !draft.accuracyMeters.isFinite ||
        draft.accuracyMeters < 0 ||
        draft.accuracyMeters > 40075000) {
      throw const CleanupEvidenceRejection('Bukti pembersihan tidak valid.');
    }

    final report = _reports.doc(id);
    final current = await _readConfirmedReport(id);
    final existing = await _existingCleanupEvidence(
      current,
      uid,
      draft,
      fields,
    );
    if (existing != null) return existing;
    _requireEvidenceAction(current, uid, draft);
    final ownerReport = await _ownerReport(uid, current);
    if (ownerReport.cleanupRejection case final rejection?) {
      if (draft.photo.capturedAt.isBefore(rejection.decidedAt)) {
        throw const CleanupEvidenceRejection(
          'Ambil foto baru setelah bukti ditolak.',
        );
      }
    }
    try {
      await _photos.upload(
        uid: uid,
        reportId: id,
        attemptId: draft.attemptId,
        bytes: bytes,
      );
      await _firestore.runTransaction<void>((transaction) async {
        final document = await transaction.get(report);
        _requireEvidenceAction(document, uid, draft);
        transaction.update(report, {
          'status': awaitingVerificationStatus,
          'cleanupEvidence': {
            ...fields,
            'submittedAt': FieldValue.serverTimestamp(),
          },
        });
      }, maxAttempts: 1);
    } catch (error) {
      // Storage or Firestore can fail after a concurrent attempt wins.
      final confirmed = await _readConfirmedReport(id);
      final winner = await _existingCleanupEvidence(
        confirmed,
        uid,
        draft,
        fields,
      );
      if (winner != null) return winner;
      // A denial alone cannot reopen a draft after an earlier lost response.
      // Only reach this rejection after the server read confirms no receipt.
      if (error is ReportPhotoConflict) {
        throw const CleanupEvidenceRejection(
          'Foto untuk percobaan bukti ini tidak cocok.',
        );
      }
      if (error is ReportPhotoAccessDenied ||
          error is FirebaseException &&
              (error.code == 'permission-denied' ||
                  error.code == 'unauthorized')) {
        throw const CleanupEvidenceRejection(
          'Bukti ditolak server. Periksa jadwal, waktu perangkat, dan akun.',
        );
      }
      rethrow;
    }
    final confirmed = await _readConfirmedReport(id);
    return await _existingCleanupEvidence(confirmed, uid, draft, fields) ??
        (throw const ReportFailure('Bukti belum dikonfirmasi server.'));
  }

  Future<CleanupEvidenceResult?> _existingCleanupEvidence(
    DocumentSnapshot<Map<String, dynamic>> document,
    String uid,
    CleanupEvidenceDraft draft,
    Map<String, Object> requested,
  ) async {
    final data = document.data();
    if (data?['uid'] != uid || data?['cleanupEvidence'] == null) return null;
    final evidence = data!['cleanupEvidence'] as Map<String, dynamic>;
    if (evidence['photoPath'] == requested['photoPath']) {
      return (
        report: await _ownerReport(uid, document),
        conflict: !_matchesFields(evidence, requested),
      );
    }
    final prior = (await _readConfirmed(
      _reviewRef(document.id, draft.attemptId),
    )).data();
    if (prior?['evidence'] is Map) {
      return (
        report: await _ownerReport(uid, document),
        conflict: !_matchesFields(prior!['evidence'], requested),
      );
    }
    if (data['status'] == cleanupRejectedStatus &&
        evidence['photoPath'] == draft.replacesPhotoPath) {
      return null;
    }
    return (report: await _ownerReport(uid, document), conflict: true);
  }

  void _requireEvidenceAction(
    DocumentSnapshot<Map<String, dynamic>> document,
    String uid,
    CleanupEvidenceDraft draft,
  ) {
    final data = document.data();
    final action = data?['action'];
    final status = data?['status'];
    final evidence = data?['cleanupEvidence'];
    final eligible =
        (status == actionInProgressStatus &&
            evidence == null &&
            draft.replacesPhotoPath == null) ||
        (status == cleanupRejectedStatus &&
            evidence is Map &&
            evidence['photoPath'] == draft.replacesPhotoPath);
    final workParty =
        action is Map<String, dynamic> &&
        action['kind'] == WorkPartyAction.kind &&
        action['scheduledAt'] is Timestamp &&
        !draft.photo.capturedAt.isBefore(
          (action['scheduledAt'] as Timestamp).toDate(),
        );
    final fundraising =
        action is Map<String, dynamic> &&
        action['kind'] == FundraisingAction.kind &&
        data?['fundraisingListingId'] is String &&
        isFundraisingListingId(data!['fundraisingListingId']) &&
        data['fundraisingPublishedAt'] is Timestamp &&
        !draft.photo.capturedAt.isBefore(
          (data['fundraisingPublishedAt'] as Timestamp).toDate(),
        );
    if (data?['uid'] != uid || !eligible || !(workParty || fundraising)) {
      throw const CleanupEvidenceRejection(
        'Bukti hanya untuk kerja bakti terjadwal atau kampanye terbit yang memenuhi syarat.',
      );
    }
  }

  @override
  Future<Uint8List> loadPhoto(String uid, SavedReport report) =>
      _loadPhoto(uid, uid, report);

  @override
  Future<Uint8List> loadCleanupPhoto(String uid, SavedReport report) =>
      _loadPhoto(uid, uid, report, after: true);

  @override
  Future<Uint8List> loadReviewPhoto(
    String adminUid,
    PendingCleanup item, {
    required bool after,
    required bool Function() isCurrent,
  }) async {
    if (adminUid == item.ownerUid ||
        item.report.status != awaitingVerificationStatus) {
      throw const ReportPhotoAccessDenied();
    }
    return _loadPhoto(
      adminUid,
      item.ownerUid,
      item.report,
      after: after,
      isCurrent: isCurrent,
    );
  }

  Future<Uint8List> _loadPhoto(
    String uid,
    String ownerUid,
    SavedReport report, {
    bool after = false,
    bool Function()? isCurrent,
  }) async {
    if (!after &&
        report.photoPath != 'reports/$ownerUid/${report.id}/before.jpg') {
      throw const ReportFailure('Foto laporan tidak valid.');
    }
    return _photos.read(
      uid: uid,
      ownerUid: ownerUid,
      reportId: report.id,
      attemptId: after
          ? cleanupAttemptId(
              ownerUid,
              report.id,
              report.cleanupEvidence?.photoPath,
            )
          : null,
      isCurrent: isCurrent,
    );
  }

  SavedReport _savedReport(
    DocumentSnapshot<Map<String, dynamic>> document, {
    WorkPartyAction? committedAction,
    FundraisingAction? committedFundraising,
    ({String note, DateTime decidedAt})? rejection,
  }) {
    final data = document.data()!;
    final photoPath = data['photoPath'];
    return SavedReport(
      id: document.id,
      category: data['category'] as String,
      volume: data['volume'] as String,
      status: committedAction == null && committedFundraising == null
          ? data['status'] as String
          : actionInProgressStatus,
      description: data['description'] as String,
      location: ReportLocation(
        (data['latitude'] as num).toDouble(),
        (data['longitude'] as num).toDouble(),
        (data['accuracy'] as num).toDouble(),
      ),
      capturedAt: (data['capturedAt'] as Timestamp).toDate(),
      createdAt: (data['createdAt'] as Timestamp).toDate(),
      photoPath: photoPath is String ? photoPath : null,
      photoFromGallery: data['photoSource'] == 'gallery',
      action: committedAction ?? _readAction(data['action']),
      fundraisingAction:
          committedFundraising ?? _readFundraising(data['action']),
      fundraisingListingId: data['fundraisingListingId'] is String
          ? data['fundraisingListingId'] as String
          : null,
      fundraisingPublishedAt: data['fundraisingPublishedAt'] is Timestamp
          ? (data['fundraisingPublishedAt'] as Timestamp).toDate()
          : null,
      cleanupEvidence: _readCleanupEvidence(data['cleanupEvidence']),
      cleanupRejection: rejection,
    );
  }

  CleanupEvidence? _readCleanupEvidence(Object? value) {
    if (value == null) return null;
    final data = value as Map<String, dynamic>;
    return CleanupEvidence(
      photoPath: data['photoPath'] as String,
      capturedAt: (data['capturedAt'] as Timestamp).toDate(),
      submittedAt: (data['submittedAt'] as Timestamp).toDate(),
      distanceMeters: (data['distanceMeters'] as num).toDouble(),
      accuracyMeters: (data['accuracyMeters'] as num).toDouble(),
    );
  }

  WorkPartyAction? _readAction(Object? value) {
    if (value == null) return null;
    final data = value as Map<String, dynamic>;
    if (data['kind'] == FundraisingAction.kind) return null;
    if (data['kind'] != WorkPartyAction.kind) {
      throw const ReportFailure('Jenis aksi tidak valid.');
    }
    return WorkPartyAction(
      scheduledAt: (data['scheduledAt'] as Timestamp).toDate(),
      timeZone: WorkPartyTimeZone.values.firstWhere(
        (zone) => zone.label == data['timeZone'],
      ),
      meetingPoint: data['meetingPoint'] as String,
      volunteerQuota: data['volunteerQuota'] as int,
    );
  }

  FundraisingAction? _readFundraising(Object? value) {
    if (value == null) return null;
    if (value is! Map<String, dynamic>) {
      throw const ReportFailure('Jenis aksi tidak valid.');
    }
    if (value['kind'] == WorkPartyAction.kind) return null;
    if (value['kind'] != FundraisingAction.kind) {
      throw const ReportFailure('Jenis aksi tidak valid.');
    }
    return FundraisingAction(
      targetRupiah: value['targetRupiah'] as int,
      costBreakdown: (value['costBreakdown'] as List).map((item) {
        final cost = item as Map<String, dynamic>;
        return FundraisingCost(
          description: cost['description'] as String,
          amountRupiah: cost['amountRupiah'] as int,
        );
      }).toList(),
      deadlineAt: (value['deadlineAt'] as Timestamp).toDate(),
      timeZone: WorkPartyTimeZone.values.firstWhere(
        (zone) => zone.label == value['timeZone'],
      ),
    );
  }

  @override
  Future<void> submit(String uid, String id, ReportDraft draft) async {
    final photoPath = 'reports/$uid/$id/before.jpg';
    try {
      await _photos.upload(uid: uid, reportId: id, bytes: draft.photo.jpeg);
    } on ReportPhotoUnavailable catch (error) {
      throw ReportRejection(error.message);
    } on ReportPhotoConflict {
      throw const ReportRejection('Foto untuk ID laporan ini tidak cocok.');
    }

    final report = _reports.doc(id);
    final data = {
      'uid': uid,
      'photoPath': photoPath,
      'latitude': draft.location.latitude,
      'longitude': draft.location.longitude,
      'accuracy': draft.location.accuracy,
      'category': draft.category.label,
      'volume': draft.volume.label,
      'description': draft.description,
      'capturedAt': Timestamp.fromDate(draft.photo.capturedAt),
      if (draft.photo.fromGallery) 'photoSource': 'gallery',
    };
    try {
      // Keep retries explicit so a rejection cannot mask an earlier uncertain commit.
      await _firestore.runTransaction<void>((transaction) async {
        final existing = (await transaction.get(report)).data();
        // Only compare original fields; a committed report may have an action.
        if (existing == null) {
          transaction.set(report, {
            ...data,
            'createdAt': FieldValue.serverTimestamp(),
            'status': reportedStatus,
          });
        } else if (data.entries.any(
          (field) => existing[field.key] != field.value,
        )) {
          throw const ReportFailure(
            'ID laporan sudah dipakai oleh laporan lain.',
          );
        }
      }, maxAttempts: 1);
    } on FirebaseException catch (error) {
      if (error.code == 'permission-denied' ||
          error.code == 'invalid-argument') {
        throw const ReportRejection(
          'Laporan ditolak. Periksa rincian dan waktu perangkat; ambil ulang foto jika perlu.',
        );
      }
      rethrow;
    }
  }
}

class _FirestoreReportCursor implements ReportCursor {
  const _FirestoreReportCursor(this.uid, this.document);

  final String uid;
  final QueryDocumentSnapshot<Map<String, dynamic>> document;
}

class _CleanupQueueCursor implements ReportCursor {
  const _CleanupQueueCursor(this.document);

  final QueryDocumentSnapshot<Map<String, dynamic>> document;
}
