import 'package:cloud_firestore/cloud_firestore.dart';

import '../report/report.dart' show actionInProgressStatus;
import '../report/work_party_action.dart';
import 'work_party_enrollment.dart';
import 'work_party_listing.dart';

const _server = GetOptions(source: Source.server);

class FirebaseWorkPartyEnrollmentRepository
    implements
        WorkPartyEnrollmentRepository,
        WorkPartyPrivateEnrollmentRepository {
  const FirebaseWorkPartyEnrollmentRepository(this._firestore);

  final FirebaseFirestore _firestore;

  DocumentReference<Map<String, dynamic>> _document(
    String collection,
    String id,
  ) {
    if (!isWorkPartyListingId(id)) throw ArgumentError.value(id, 'listingId');
    return _firestore.collection(collection).doc(id);
  }

  CollectionReference<Map<String, dynamic>> _registrations(String uid) =>
      _firestore.collection('users/$uid/workPartyRegistrations');

  Future<Map<String, dynamic>?> _read(
    DocumentReference<Map<String, dynamic>> ref,
  ) async {
    final snapshot = await ref.get(_server);
    _requireConfirmed(snapshot.metadata);
    return snapshot.data();
  }

  void _requireConfirmed(SnapshotMetadata metadata) {
    if (metadata.isFromCache || metadata.hasPendingWrites) {
      throw WorkPartyEnrollmentFailure.unconfirmed;
    }
  }

  @override
  Future<WorkPartyEnrollment?> getEnrollment(String id) =>
      _getEnrollment(_document('workPartyListings', id), id);

  @override
  Future<WorkPartyEnrollment?> getPrivateEnrollment(String id) =>
      _getEnrollment(_document('workPartyInvitationListings', id), id);

  Future<WorkPartyEnrollment?> _getEnrollment(
    DocumentReference<Map<String, dynamic>> listing,
    String id,
  ) async {
    try {
      final data = await _read(_document('workPartyEnrollments', id));
      return data == null ? null : WorkPartyEnrollment.fromFields(data);
    } on FirebaseException catch (error) {
      if (error.code == 'permission-denied' && await _read(listing) == null) {
        throw WorkPartyEnrollmentFailure.unavailable;
      }
      rethrow;
    }
  }

  @override
  Future<WorkPartyRegistration?> getRegistration(String uid, String id) async {
    final data = await _read(_document(_registrations(uid).path, id));
    return data == null ? null : WorkPartyRegistration.fromFields(id, data);
  }

  @override
  Future<String> getMeetingPoint(String id) async {
    final data = await _read(_document('workPartyMeetingPoints', id));
    final point = data?['meetingPoint'];
    if (data?.length != 1 || point is! String || point.isEmpty) {
      throw const FormatException('Titik temu tidak tersedia.');
    }
    return point;
  }

  @override
  Future<WorkPartyRegistrationPage> listOwnRegistrations(
    String uid, {
    WorkPartyRegistrationCursor? after,
  }) async {
    var query = _registrations(uid).orderBy('scheduledAt', descending: true);
    if (after != null) {
      if (after is! _FirestoreRegistrationCursor || after.uid != uid) {
        throw ArgumentError.value(after, 'after');
      }
      query = query.startAfterDocument(after.document);
    }
    final snapshot = await query
        .limit(workPartyRegistrationPageSize + 1)
        .get(_server);
    _requireConfirmed(snapshot.metadata);
    final page = snapshot.docs.take(workPartyRegistrationPageSize);
    return WorkPartyRegistrationPage(
      [
        for (final doc in page)
          WorkPartyRegistration.fromFields(doc.id, doc.data()),
      ],
      next: snapshot.docs.length > workPartyRegistrationPageSize
          ? _FirestoreRegistrationCursor(uid, page.last)
          : null,
    );
  }

  @override
  Future<WorkPartyEnrollment> activate(
    String uid,
    String reportId,
    String id,
  ) async {
    final listing = _document('workPartyListings', id);
    final enrollment = _document('workPartyEnrollments', id);
    final meeting = _document('workPartyMeetingPoints', id);
    final report = _firestore.collection('reports').doc(reportId);
    var checkedOwner = false;
    Object? failure;
    try {
      await _firestore.runTransaction<void>((transaction) async {
        final data = (await transaction.get(report)).data();
        final action = data?['action'];
        if (data == null ||
            data['uid'] != uid ||
            data['listingId'] != id ||
            data['invitationOnly'] == true ||
            data['status'] != actionInProgressStatus ||
            action is! Map<String, dynamic> ||
            action['kind'] != WorkPartyAction.kind) {
          throw WorkPartyEnrollmentFailure.rejected;
        }
        checkedOwner = true;
        if (!(await transaction.get(listing)).exists) {
          throw WorkPartyEnrollmentFailure.unavailable;
        }
        if ((await transaction.get(enrollment)).exists) return;
        transaction.set(enrollment, {
          'volunteerQuota': action['volunteerQuota'],
          'volunteerCount': 0,
        });
        transaction.set(meeting, {'meetingPoint': action['meetingPoint']});
      }, maxAttempts: 1);
    } catch (error) {
      failure = error;
    }

    // Public enrollment data cannot confirm activation for an unverified owner.
    if (!checkedOwner) {
      throw failure ?? WorkPartyEnrollmentFailure.unconfirmed;
    }
    final current = await _activeEnrollment(listing, id);
    if (current != null) return current;
    throw _writeFailure(failure);
  }

  @override
  Future<WorkPartyRegistration> join(String uid, String id) =>
      _join(uid, id, _document('workPartyListings', id));

  @override
  Future<WorkPartyRegistration> joinPrivate(String uid, String id) =>
      _join(uid, id, _document('workPartyInvitationListings', id));

  Future<WorkPartyRegistration> _join(
    String uid,
    String id,
    DocumentReference<Map<String, dynamic>> listing,
  ) async {
    final enrollment = _document('workPartyEnrollments', id);
    final registration = _document(_registrations(uid).path, id);
    Object? failure;
    try {
      await _firestore.runTransaction<void>((transaction) async {
        // A member can check their receipt even after publication is withdrawn.
        if ((await transaction.get(registration)).exists) return;
        final fields = (await transaction.get(listing)).data();
        if (fields == null) throw WorkPartyEnrollmentFailure.unavailable;
        WorkPartyListing.fromFields(id, fields);
        final data = (await transaction.get(enrollment)).data();
        if (data == null) throw WorkPartyEnrollmentFailure.unavailable;
        final current = WorkPartyEnrollment.fromFields(data);
        if (current.isFull) throw WorkPartyEnrollmentFailure.full;
        transaction.update(enrollment, {'volunteerCount': current.count + 1});
        // The decoder validates the summary, but its DateTime loses precision.
        transaction.set(registration, {
          ...fields,
          'joinedAt': FieldValue.serverTimestamp(),
        });
      }, maxAttempts: 1);
    } catch (error) {
      failure = error;
    }

    final receipt = await getRegistration(uid, id);
    if (receipt != null) return receipt;
    try {
      final current = await _activeEnrollment(listing, id);
      if (current == null) throw WorkPartyEnrollmentFailure.unavailable;
      if (current.isFull) throw WorkPartyEnrollmentFailure.full;
    } on WorkPartyEnrollmentFailure catch (error) {
      if (error != WorkPartyEnrollmentFailure.full &&
          error != WorkPartyEnrollmentFailure.unavailable) {
        rethrow;
      }
      // A concurrent join may have landed before full/withdrawal was observed.
      final receipt = await getRegistration(uid, id);
      if (receipt != null) return receipt;
      rethrow;
    }
    throw _writeFailure(failure);
  }

  Future<WorkPartyEnrollment?> _activeEnrollment(
    DocumentReference<Map<String, dynamic>> listing,
    String id,
  ) async {
    if (await _read(listing) == null) {
      throw WorkPartyEnrollmentFailure.unavailable;
    }
    return _getEnrollment(listing, id);
  }

  WorkPartyEnrollmentFailure _writeFailure(Object? error) {
    if (error is FirebaseException &&
        (error.code == 'permission-denied' ||
            error.code == 'invalid-argument')) {
      return WorkPartyEnrollmentFailure.rejected;
    }
    return WorkPartyEnrollmentFailure.unconfirmed;
  }
}

class _FirestoreRegistrationCursor implements WorkPartyRegistrationCursor {
  const _FirestoreRegistrationCursor(this.uid, this.document);

  final String uid;
  final QueryDocumentSnapshot<Map<String, dynamic>> document;
}
