import 'package:cloud_firestore/cloud_firestore.dart';

import '../report/report.dart' show actionInProgressStatus;
import '../report/work_party_action.dart';
import 'work_party_listing.dart';

const _server = GetOptions(source: Source.server);

class FirebaseWorkPartyListingRepository implements WorkPartyListingRepository {
  const FirebaseWorkPartyListingRepository(this._firestore);

  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _listings =>
      _firestore.collection('workPartyListings');

  DocumentReference<Map<String, dynamic>> _report(String reportId) =>
      _firestore.collection('reports').doc(reportId);

  DocumentReference<Map<String, dynamic>> _listing(String id) {
    if (!isWorkPartyListingId(id)) throw ArgumentError.value(id, 'listingId');
    return _listings.doc(id);
  }

  @override
  String newId() => _listings.doc().id;

  @override
  Future<WorkPartyListing?> get(String id) async {
    final snapshot = await _listing(id).get(_server);
    _requireConfirmed(snapshot.metadata);
    final data = snapshot.data();
    return data == null ? null : WorkPartyListing.fromFields(id, data);
  }

  @override
  Future<List<WorkPartyListing>> listUpcoming(DateTime now) async {
    final snapshot = await _listings
        .where('scheduledAt', isGreaterThan: Timestamp.fromDate(now))
        .orderBy('scheduledAt')
        .limit(workPartyListingLimit)
        .get(_server);
    _requireConfirmed(snapshot.metadata);
    return [
      for (final doc in snapshot.docs)
        WorkPartyListing.fromFields(doc.id, doc.data()),
    ];
  }

  @override
  Future<WorkPartyPublication?> checkPublication(
    String uid,
    String reportId,
  ) async {
    final snapshot = await _report(reportId).get(_server);
    _requireConfirmed(snapshot.metadata);
    final pointer = _pointer(_ownedReport(snapshot, uid));
    return pointer == null
        ? null
        : WorkPartyPublication(pointer, await get(pointer));
  }

  @override
  Future<WorkPartyPublication> publish(
    String uid,
    String reportId,
    WorkPartyListingCandidate candidate,
  ) async {
    final listing = _listing(candidate.id);
    final report = _report(reportId);
    final link = _firestore
        .collection('workPartyListingLinks')
        .doc(candidate.id);
    Object? failure;
    try {
      await _firestore.runTransaction<void>((transaction) async {
        final data = _ownedReport(await transaction.get(report), uid);
        if (_pointer(data) != null) return;
        final action = data['action'];
        if (data['status'] != actionInProgressStatus ||
            action is! Map<String, dynamic> ||
            action['kind'] != WorkPartyAction.kind) {
          throw const WorkPartySharingRejection();
        }

        // Keep Firestore's canonical Timestamp, including sub-microsecond data.
        final fields = workPartyListingFields(
          action['scheduledAt'] as Timestamp,
          action['timeZone'] as String,
          candidate.area,
        );
        transaction.update(report, {'listingId': candidate.id});
        transaction.set(link, {'reportId': reportId});
        transaction.set(listing, fields);
      }, maxAttempts: 1);
    } catch (error) {
      failure = error;
    }

    // The server's immutable pointer wins, including a competing publication
    // or one already withdrawn. An unconfirmed read leaves this attempt open.
    final publication = await checkPublication(uid, reportId);
    if (publication != null) return publication;
    if (failure is WorkPartySharingRejection ||
        (failure is FirebaseException &&
            (failure.code == 'permission-denied' ||
                failure.code == 'invalid-argument'))) {
      throw const WorkPartySharingRejection();
    }
    throw failure ?? StateError('Publikasi belum dikonfirmasi server.');
  }

  @override
  Future<void> withdraw(String uid, String reportId, String listingId) async {
    final listing = _listing(listingId);
    final report = _report(reportId);
    Object? failure;
    try {
      await _firestore.runTransaction<void>((transaction) async {
        final data = _ownedReport(await transaction.get(report), uid);
        if (_pointer(data) != listingId) {
          throw const WorkPartySharingRejection();
        }
        if ((await transaction.get(listing)).exists) {
          transaction.delete(listing);
        }
      }, maxAttempts: 1);
    } catch (error) {
      failure = error;
    }
    final publication = await checkPublication(uid, reportId);
    if (publication != null &&
        publication.id == listingId &&
        publication.listing == null) {
      return;
    }
    throw failure ?? StateError('Penarikan belum dikonfirmasi server.');
  }

  Map<String, dynamic> _ownedReport(
    DocumentSnapshot<Map<String, dynamic>> snapshot,
    String uid,
  ) {
    final data = snapshot.data();
    if (data == null || data['uid'] != uid) {
      throw StateError('Laporan pemilik tidak tersedia.');
    }
    return data;
  }

  String? _pointer(Map<String, dynamic> data) {
    if (!data.containsKey('listingId')) return null;
    final id = data['listingId'];
    if (!isWorkPartyListingId(id)) {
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
