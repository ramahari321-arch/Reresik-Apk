import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';

import 'read_report_photo_native.dart'
    if (dart.library.js_interop) 'read_report_photo_web.dart';
import 'report.dart';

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
    final document = await _reports.doc(id).get(_server);
    if (document.data()?['uid'] != uid) return null;
    return _savedReport(document);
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

  SavedReport _savedReport(DocumentSnapshot<Map<String, dynamic>> document) {
    final data = document.data()!;
    final photoPath = data['photoPath'];
    return SavedReport(
      id: document.id,
      category: data['category'] as String,
      volume: data['volume'] as String,
      status: data['status'] as String,
      description: data['description'] as String,
      location: ReportLocation(
        (data['latitude'] as num).toDouble(),
        (data['longitude'] as num).toDouble(),
        (data['accuracy'] as num).toDouble(),
      ),
      capturedAt: (data['capturedAt'] as Timestamp).toDate(),
      createdAt: (data['createdAt'] as Timestamp).toDate(),
      photoPath: photoPath is String ? photoPath : null,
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
        if (existing == null) {
          transaction.set(report, {
            ...data,
            'createdAt': FieldValue.serverTimestamp(),
            'status': 'Dilaporkan',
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
