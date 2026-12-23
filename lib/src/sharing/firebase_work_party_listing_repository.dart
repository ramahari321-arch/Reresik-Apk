import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../notification/push_event_client.dart';
import '../report/report.dart' show actionInProgressStatus;
import '../report/work_party_action.dart';
import 'work_party_listing.dart';
import 'work_party_invitation.dart';

const _server = GetOptions(source: Source.server);

class FirebaseWorkPartyListingRepository
    implements WorkPartyListingRepository, WorkPartyInvitationRepository {
  const FirebaseWorkPartyListingRepository(this._firestore, {this.events});

  final FirebaseFirestore _firestore;
  final PushEventClient? events;

  CollectionReference<Map<String, dynamic>> get _listings =>
      _firestore.collection('workPartyListings');

  DocumentReference<Map<String, dynamic>> _report(String reportId) =>
      _firestore.collection('reports').doc(reportId);

  DocumentReference<Map<String, dynamic>> _listing(
    String id, {
    bool private = false,
  }) {
    if (!isWorkPartyListingId(id)) throw ArgumentError.value(id, 'listingId');
    return private
        ? _firestore.collection('workPartyInvitationListings').doc(id)
        : _listings.doc(id);
  }

  @override
  String newId() => _listings.doc().id;

  @override
  Future<WorkPartyListing?> get(String id) => _get(_listing(id));

  @override
  Future<WorkPartyListing?> getPrivate(String id) =>
      _get(_listing(id, private: true));

  Future<WorkPartyListing?> _get(
    DocumentReference<Map<String, dynamic>> reference,
  ) async {
    final snapshot = await reference.get(_server);
    _requireConfirmed(snapshot.metadata);
    final data = snapshot.data();
    return data == null
        ? null
        : WorkPartyListing.fromFields(reference.id, data);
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
    final report = _ownedReport(snapshot, uid);
    final pointer = _pointer(report);
    if (pointer == null) return null;
    final private = report['invitationOnly'] == true;
    return WorkPartyPublication(
      pointer,
      await _get(_listing(pointer, private: private)),
      invitationOnly: private,
    );
  }

  @override
  Future<WorkPartyPublication> publish(
    String uid,
    String reportId,
    WorkPartyListingCandidate candidate,
  ) => _publish(uid, reportId, candidate, private: false);

  @override
  Future<WorkPartyPublication> publishPrivate(
    String uid,
    String reportId,
    WorkPartyListingCandidate candidate,
  ) => _publish(uid, reportId, candidate, private: true);

  Future<WorkPartyPublication> _publish(
    String uid,
    String reportId,
    WorkPartyListingCandidate candidate, {
    required bool private,
  }) async {
    final listing = _listing(candidate.id, private: private);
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
        transaction.update(report, {
          'listingId': candidate.id,
          if (private) 'invitationOnly': true,
        });
        transaction.set(link, {'reportId': reportId});
        transaction.set(listing, fields);
        if (private) {
          transaction.set(
            _firestore.collection('workPartyEnrollments').doc(candidate.id),
            {'volunteerQuota': action['volunteerQuota'], 'volunteerCount': 0},
          );
          transaction.set(
            _firestore.collection('workPartyMeetingPoints').doc(candidate.id),
            {'meetingPoint': action['meetingPoint']},
          );
        }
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
    final report = _report(reportId);
    Object? failure;
    try {
      await _firestore.runTransaction<void>((transaction) async {
        final data = _ownedReport(await transaction.get(report), uid);
        if (_pointer(data) != listingId) {
          throw const WorkPartySharingRejection();
        }
        final listing = _listing(
          listingId,
          private: data['invitationOnly'] == true,
        );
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

  CollectionReference<Map<String, dynamic>> _invitations(String uid) =>
      _firestore.collection('users/$uid/workPartyInvitations');

  @override
  Future<bool> hasOwnInvitation(String uid, String id) async {
    if (!isWorkPartyListingId(id)) throw ArgumentError.value(id, 'listingId');
    final snapshot = await _invitations(uid).doc(id).get(_server);
    _requireConfirmed(snapshot.metadata);
    return snapshot.exists;
  }

  @override
  Future<WorkPartyInvitationPage> listOwnInvitations(
    String uid, {
    WorkPartyInvitationCursor? after,
  }) async {
    var query = _invitations(uid).orderBy('invitedAt', descending: true);
    if (after != null) {
      if (after is! _InvitationCursor || after.uid != uid) {
        throw ArgumentError.value(after, 'after');
      }
      query = query.startAfterDocument(after.document);
    }
    final snapshot = await query
        .limit(workPartyInvitationPageSize + 1)
        .get(_server);
    _requireConfirmed(snapshot.metadata);
    final page = snapshot.docs.take(workPartyInvitationPageSize);
    return WorkPartyInvitationPage(
      [
        for (final doc in page)
          WorkPartyInvitation.fromFields(doc.id, doc.data()),
      ],
      next: snapshot.docs.length > workPartyInvitationPageSize
          ? _InvitationCursor(uid, page.last)
          : null,
    );
  }

  @override
  Future<void> sendInvitation(
    String uid,
    String reportId,
    String id,
    String code,
  ) async {
    final recipient = workPartyInvitationRecipient(code, uid);
    if (recipient == null) throw ArgumentError.value(code, 'code');
    final listing = _listing(id, private: true);
    final invitation = _invitations(recipient).doc(id);
    final report = _report(reportId);
    Object? failure;
    try {
      await _firestore.runTransaction<void>((transaction) async {
        final owner = _ownedReport(await transaction.get(report), uid);
        if (_pointer(owner) != id || owner['invitationOnly'] != true) {
          throw const WorkPartySharingRejection();
        }
        if ((await transaction.get(invitation)).exists) return;
        final fields = (await transaction.get(listing)).data();
        if (fields == null) throw const WorkPartySharingRejection();
        WorkPartyListing.fromFields(id, fields);
        transaction.set(invitation, {
          ...fields,
          'invitedAt': FieldValue.serverTimestamp(),
        });
      }, maxAttempts: 1);
    } catch (error) {
      failure = error;
    }
    final owner = await report.get(_server);
    _requireConfirmed(owner.metadata);
    final data = _ownedReport(owner, uid);
    if (_pointer(data) != id || data['invitationOnly'] != true) {
      throw const WorkPartySharingRejection();
    }
    final receipt = await invitation.get(_server);
    _requireConfirmed(receipt.metadata);
    if (receipt.data() case final fields?) {
      WorkPartyInvitation.fromFields(id, fields);
      unawaited(events?.invited(uid, recipient, id));
      return;
    }
    if (failure is WorkPartySharingRejection ||
        (failure is FirebaseException && failure.code == 'permission-denied')) {
      throw const WorkPartySharingRejection();
    }
    throw failure ?? StateError('Undangan belum dikonfirmasi server.');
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

class _InvitationCursor implements WorkPartyInvitationCursor {
  const _InvitationCursor(this.uid, this.document);

  final String uid;
  final QueryDocumentSnapshot<Map<String, dynamic>> document;
}
