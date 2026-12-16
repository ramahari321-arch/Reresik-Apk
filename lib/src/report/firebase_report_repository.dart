import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';

import 'read_report_photo_native.dart'
    if (dart.library.js_interop) 'read_report_photo_web.dart';
import 'report.dart';
import 'work_party_action.dart';

const _pageSize = 20;
const _server = GetOptions(source: Source.server);

class FirebaseReportRepository implements ReportRepository {
  const FirebaseReportRepository(this._firestore, this._storage);

  final FirebaseFirestore _firestore;
  final FirebaseStorage _storage;

  CollectionReference<Map<String, dynamic>> get _reports =>
      _firestore.collection('reports');

  @override
  String newId(String uid) => '${uid}_${_reports.doc().id}';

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
    return _savedReport(document);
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

  Future<DocumentSnapshot<Map<String, dynamic>>> _readConfirmedReport(
    String id,
  ) async {
    final document = await _reports.doc(id).get(_server);
    // Even a server snapshot can include unacknowledged local writes.
    if (document.metadata.isFromCache || document.metadata.hasPendingWrites) {
      throw const ReportFailure('Data laporan belum dikonfirmasi server.');
    }
    return document;
  }

  Map<String, Object> _workPartyFields(WorkPartyAction action) => {
    'kind': WorkPartyAction.kind,
    'scheduledAt': Timestamp.fromDate(action.scheduledAt),
    'timeZone': action.timeZone.label,
    'meetingPoint': action.meetingPoint,
    'volunteerQuota': action.volunteerQuota,
  };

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
        report.status == actionInProgressStatus &&
        fields.length == requested.length &&
        requested.entries.every((field) => fields[field.key] == field.value);
    return (report: report, conflict: !matches);
  }

  @override
  Future<Uint8List> loadPhoto(String uid, SavedReport report) async {
    const invalidPhoto = ReportFailure('Foto laporan tidak valid.');
    final expectedPath = 'reports/$uid/${report.id}/before.jpg';
    if (report.photoPath != expectedPath) throw invalidPhoto;

    final photo = _storage.ref(expectedPath);
    final metadata = await photo.getMetadata();
    final size = metadata.size;
    if (metadata.contentType != 'image/jpeg' ||
        size == null ||
        size <= 0 ||
        size > reportPhotoByteLimit) {
      throw invalidPhoto;
    }
    final bytes = await readReportPhoto(photo, reportPhotoByteLimit);
    if (bytes == null || bytes.length != size) throw invalidPhoto;
    return bytes;
  }

  SavedReport _savedReport(
    DocumentSnapshot<Map<String, dynamic>> document, {
    WorkPartyAction? committedAction,
  }) {
    final data = document.data()!;
    final photoPath = data['photoPath'];
    return SavedReport(
      id: document.id,
      category: data['category'] as String,
      volume: data['volume'] as String,
      status: committedAction == null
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
      action: committedAction ?? _readAction(data['action']),
    );
  }

  WorkPartyAction? _readAction(Object? value) {
    if (value == null) return null;
    final data = value as Map<String, dynamic>;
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

  @override
  Future<void> submit(String uid, String id, ReportDraft draft) async {
    final photoPath = 'reports/$uid/$id/before.jpg';
    final photo = _storage.ref(photoPath);
    try {
      await _ensurePhoto(photo, draft.photo);
    } on ReportFailure catch (error) {
      throw ReportRejection(error.message);
    } on FirebaseException {
      throw const ReportRejection('Foto belum dapat disimpan. Coba lagi.');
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

  Future<void> _ensurePhoto(Reference reference, ReportPhoto photo) async {
    try {
      final existing = await reference.getMetadata();
      if (existing.contentType != 'image/jpeg' ||
          existing.size != photo.jpeg.length) {
        throw const ReportFailure('Foto untuk ID laporan ini tidak cocok.');
      }
    } on FirebaseException catch (error) {
      if (error.code != 'object-not-found') rethrow;
      await reference.putData(
        photo.jpeg,
        SettableMetadata(contentType: 'image/jpeg'),
      );
    }
    // Keep the immutable object if Firestore fails. A retry can reuse it even
    // when the previous transaction committed but its result was lost.
  }
}

class _FirestoreReportCursor implements ReportCursor {
  const _FirestoreReportCursor(this.uid, this.document);

  final String uid;
  final QueryDocumentSnapshot<Map<String, dynamic>> document;
}
