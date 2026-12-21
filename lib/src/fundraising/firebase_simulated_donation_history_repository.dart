import 'package:cloud_firestore/cloud_firestore.dart';

import 'simulated_donation_history.dart';

class FirebaseSimulatedDonationHistoryRepository
    implements SimulatedDonationHistoryRepository {
  const FirebaseSimulatedDonationHistoryRepository(this._firestore);

  final FirebaseFirestore _firestore;

  @override
  Future<SimulatedDonationHistoryPage> list(
    String uid, {
    SimulatedDonationHistoryCursor? after,
  }) async {
    if (uid.isEmpty || uid.contains('/')) throw ArgumentError.value(uid, 'uid');
    var query = _firestore
        .collection('users')
        .doc(uid)
        .collection('simulatedDonationHistory')
        .orderBy('createdAt', descending: true);
    if (after != null) {
      if (after is! _HistoryCursor || after.uid != uid) {
        throw ArgumentError.value(after, 'after');
      }
      query = query.startAfterDocument(after.snapshot);
    }
    final snapshot = await query
        .limit(simulatedDonationHistoryPageSize)
        .get(const GetOptions(source: Source.server));
    if (snapshot.metadata.isFromCache || snapshot.metadata.hasPendingWrites) {
      throw StateError('Riwayat belum dikonfirmasi server.');
    }
    final docs = snapshot.docs;
    return SimulatedDonationHistoryPage(
      [
        for (final doc in docs)
          SimulatedDonationHistoryItem.fromFields(doc.id, doc.data()),
      ],
      docs.length < simulatedDonationHistoryPageSize
          ? null
          : _HistoryCursor(uid, docs.last),
    );
  }
}

class _HistoryCursor implements SimulatedDonationHistoryCursor {
  const _HistoryCursor(this.uid, this.snapshot);
  final String uid;
  final QueryDocumentSnapshot<Map<String, dynamic>> snapshot;
}
