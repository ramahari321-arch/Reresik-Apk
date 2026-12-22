import 'package:cloud_firestore/cloud_firestore.dart';

import '../report/fundraising_action.dart';
import '../report/report.dart' show actionInProgressStatus;
import 'fundraising_listing.dart';

const _server = GetOptions(source: Source.server);

class FirebaseFundraisingListingRepository
    implements FundraisingListingRepository {
  const FirebaseFundraisingListingRepository(this._firestore);

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _listings =>
      _firestore.collection('fundraisingListings');

  DocumentReference<Map<String, dynamic>> _listing(String id) {
    if (!isFundraisingListingId(id)) throw ArgumentError.value(id, 'listingId');
    return _listings.doc(id);
  }

  DocumentReference<Map<String, dynamic>> _report(String id) =>
      _firestore.collection('reports').doc(id);

  @override
  String newId() => _listings.doc().id;

  @override
  Future<FundraisingListing?> get(String id) async {
    final snapshot = await _listing(id).get(_server);
    _requireConfirmed(snapshot.metadata);
    final fields = snapshot.data();
    return fields == null ? null : FundraisingListing.fromFields(id, fields);
  }

  @override
  Future<List<FundraisingListing>> listUpcoming(DateTime now) async {
    final snapshot = await _listings
        .where('deadlineAt', isGreaterThan: Timestamp.fromDate(now))
        .orderBy('deadlineAt')
        .limit(fundraisingListingLimit)
        .get(_server);
    _requireConfirmed(snapshot.metadata);
    return [
      for (final doc in snapshot.docs)
        FundraisingListing.fromFields(doc.id, doc.data()),
    ];
  }

  @override
  Future<FundraisingPublication?> checkPublication(
    String ownerUid,
    String reportId,
  ) async {
    final snapshot = await _report(reportId).get(_server);
    _requireConfirmed(snapshot.metadata);
    final pointer = _pointer(_ownedReport(snapshot, ownerUid));
    if (pointer == null) return null;
    return FundraisingPublication(pointer, await get(pointer));
  }

  @override
  Future<FundraisingPublication> publish(
    String ownerUid,
    String reportId,
    String listingId,
  ) async {
    final listing = _listing(listingId);
    final report = _report(reportId);
    final link = _firestore
        .collection('fundraisingListingLinks')
        .doc(listingId);
    Object? failure;
    try {
      await _firestore.runTransaction<void>((transaction) async {
        final data = _ownedReport(await transaction.get(report), ownerUid);
        if (_pointer(data) != null) return;
        if (data.containsKey('fundraisingPublishedAt')) {
          throw const FundraisingSharingRejection();
        }
        final action = data['action'];
        if (data['status'] != actionInProgressStatus ||
            action is! Map<String, dynamic> ||
            action['kind'] != FundraisingAction.kind ||
            action['deadlineAt'] is! Timestamp ||
            !(action['deadlineAt'] as Timestamp).toDate().isAfter(
              DateTime.now(),
            ) ||
            action['timeZone'] is! String ||
            !{'WIB', 'WITA', 'WIT'}.contains(action['timeZone']) ||
            action['targetRupiah'] is! int ||
            (action['targetRupiah'] as int) < 1 ||
            (action['targetRupiah'] as int) > fundraisingAmountLimit) {
          throw const FundraisingSharingRejection();
        }
        transaction.update(report, {
          'fundraisingListingId': listingId,
          'fundraisingPublishedAt': FieldValue.serverTimestamp(),
        });
        transaction.set(link, {'reportId': reportId});
        transaction.set(
          listing,
          fundraisingListingFields(
            action['deadlineAt'] as Timestamp,
            action['timeZone'] as String,
            action['targetRupiah'] as int,
          ),
        );
      }, maxAttempts: 1);
    } catch (error) {
      failure = error;
    }

    final publication = await checkPublication(ownerUid, reportId);
    if (publication != null) return publication;
    if (failure is FundraisingSharingRejection ||
        (failure is FirebaseException &&
            (failure.code == 'permission-denied' ||
                failure.code == 'invalid-argument'))) {
      throw const FundraisingSharingRejection();
    }
    throw failure ?? StateError('Publikasi belum dikonfirmasi server.');
  }

  Map<String, dynamic> _ownedReport(
    DocumentSnapshot<Map<String, dynamic>> snapshot,
    String ownerUid,
  ) {
    final data = snapshot.data();
    if (data == null || data['uid'] != ownerUid) {
      throw StateError('Laporan pemilik tidak tersedia.');
    }
    return data;
  }

  String? _pointer(Map<String, dynamic> data) {
    if (!data.containsKey('fundraisingListingId')) return null;
    final id = data['fundraisingListingId'];
    if (!isFundraisingListingId(id)) {
      throw const FormatException('ID aksi tidak valid.');
    }
    return id as String;
  }

  void _requireConfirmed(SnapshotMetadata metadata) {
    if (metadata.isFromCache || metadata.hasPendingWrites) {
      throw StateError('Data aksi belum dikonfirmasi server.');
    }
  }
}
