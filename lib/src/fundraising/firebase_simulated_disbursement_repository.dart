import 'package:cloud_firestore/cloud_firestore.dart';

import 'fundraising_listing.dart';
import 'simulated_disbursement.dart';

class FirebaseSimulatedDisbursementRepository
    implements SimulatedDisbursementRepository {
  const FirebaseSimulatedDisbursementRepository(this._firestore);

  final FirebaseFirestore _firestore;

  DocumentReference<Map<String, dynamic>> _report(String id) {
    if (id.isEmpty || id.contains('/')) throw ArgumentError.value(id, 'id');
    return _firestore.collection('reports').doc(id);
  }

  @override
  Future<SimulatedDisbursement?> get(String reportId) async {
    final snapshot = await _report(reportId)
        .collection('simulatedDisbursements')
        .doc('record')
        .get(const GetOptions(source: Source.server));
    if (snapshot.metadata.isFromCache || snapshot.metadata.hasPendingWrites) {
      throw StateError('Pencairan simulasi belum dikonfirmasi server.');
    }
    final data = snapshot.data();
    return data == null ? null : SimulatedDisbursement.fromFields(data);
  }

  @override
  Future<SimulatedDisbursement?> record(
    String adminUid,
    String reportId,
  ) async {
    if (adminUid.isEmpty || adminUid.contains('/')) {
      throw ArgumentError.value(adminUid, 'adminUid');
    }
    final report = _report(reportId);
    final receipt = report.collection('simulatedDisbursements').doc('record');
    await _firestore.runTransaction<void>((transaction) async {
      if ((await transaction.get(receipt)).exists) return;
      final fields = (await transaction.get(report)).data();
      final listingId = fields?['fundraisingListingId'];
      if (fields?['status'] != 'Selesai' ||
          fields?['uid'] is! String ||
          fields?['uid'] == adminUid ||
          fields?['cleanupEvidence'] is! Map<String, dynamic> ||
          (fields?['action'] as Map<String, dynamic>?)?['kind'] !=
              'galang_dana' ||
          !isFundraisingListingId(listingId)) {
        throw StateError('Bukti kampanye belum disetujui.');
      }
      final listing = await transaction.get(
        _firestore.collection('fundraisingListings').doc(listingId as String),
      );
      final data = listing.data();
      final amount = data?['donatedRupiah'];
      final target = data?['targetRupiah'];
      if (data?['donationCount'] is! int ||
          (data!['donationCount'] as int) < 1 ||
          amount is! int ||
          target is! int ||
          amount < 1 ||
          amount > target) {
        throw StateError('Dana simulasi terkonfirmasi belum tersedia.');
      }
      transaction.set(receipt, {
        'amountRupiah': amount,
        'adminUid': adminUid,
        'createdAt': FieldValue.serverTimestamp(),
      });
    });
    return get(reportId);
  }
}
