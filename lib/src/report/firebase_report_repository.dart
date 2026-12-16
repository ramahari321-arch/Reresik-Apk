import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';

import 'report.dart';

class FirebaseReportRepository implements ReportRepository {
  const FirebaseReportRepository(this._firestore, this._storage);

  final FirebaseFirestore _firestore;
  final FirebaseStorage _storage;

  @override
  String newId(String uid) =>
      '${uid}_${_firestore.collection('reports').doc().id}';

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

    final report = _firestore.collection('reports').doc(id);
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
