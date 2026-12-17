import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;

import 'work_party_listing.dart';

const workPartyRegistrationPageSize = 20;

class WorkPartyEnrollment {
  const WorkPartyEnrollment(this.quota, this.count);

  factory WorkPartyEnrollment.fromFields(Map<String, Object?> fields) {
    final quota = fields['volunteerQuota'];
    final count = fields['volunteerCount'];
    if (fields.length != 2 ||
        quota is! int ||
        count is! int ||
        quota < 1 ||
        quota > 100 ||
        count < 0 ||
        count > quota) {
      throw const FormatException('Kuota pendaftaran tidak valid.');
    }
    return WorkPartyEnrollment(quota, count);
  }

  final int quota;
  final int count;

  bool get isFull => count == quota;
}

class WorkPartyRegistration {
  const WorkPartyRegistration(this.listing, this.joinedAt);

  factory WorkPartyRegistration.fromFields(
    String id,
    Map<String, Object?> fields,
  ) {
    final listingFields = Map<String, Object?>.of(fields);
    final joinedAt = listingFields.remove('joinedAt');
    if (joinedAt is! Timestamp) {
      throw const FormatException('Waktu pendaftaran tidak valid.');
    }
    return WorkPartyRegistration(
      WorkPartyListing.fromFields(id, listingFields),
      joinedAt.toDate(),
    );
  }

  final WorkPartyListing listing;
  final DateTime joinedAt;
}

abstract interface class WorkPartyRegistrationCursor {}

class WorkPartyRegistrationPage {
  const WorkPartyRegistrationPage(this.registrations, {this.next});

  final List<WorkPartyRegistration> registrations;
  final WorkPartyRegistrationCursor? next;
}

enum WorkPartyEnrollmentFailure implements Exception {
  full,
  unavailable,
  rejected,
  unconfirmed,
}

abstract interface class WorkPartyEnrollmentRepository {
  Future<WorkPartyEnrollment?> getEnrollment(String id);
  Future<WorkPartyRegistration?> getRegistration(String uid, String id);
  Future<String> getMeetingPoint(String id);
  Future<WorkPartyRegistrationPage> listOwnRegistrations(
    String uid, {
    WorkPartyRegistrationCursor? after,
  });
  Future<WorkPartyEnrollment> activate(String uid, String reportId, String id);
  Future<WorkPartyRegistration> join(String uid, String id);
}

abstract interface class WorkPartyPrivateEnrollmentRepository {
  Future<WorkPartyEnrollment?> getPrivateEnrollment(String id);
  Future<WorkPartyRegistration> joinPrivate(String uid, String id);
}
