import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;

import 'work_party_listing.dart';

const workPartyInvitationPageSize = 20;
final _accountCodePattern = RegExp(r'[A-Za-z0-9]{28}');

String? workPartyInvitationRecipient(String input, String sender) {
  final code = input.trim();
  return code != sender &&
          _accountCodePattern.matchAsPrefix(code)?.end == code.length
      ? code
      : null;
}

class WorkPartyInvitation {
  const WorkPartyInvitation(this.listing, this.invitedAt);

  factory WorkPartyInvitation.fromFields(
    String id,
    Map<String, Object?> fields,
  ) {
    final summary = Map<String, Object?>.of(fields);
    final invitedAt = summary.remove('invitedAt');
    if (invitedAt is! Timestamp) {
      throw const FormatException('Waktu undangan tidak valid.');
    }
    return WorkPartyInvitation(
      WorkPartyListing.fromFields(id, summary),
      invitedAt.toDate(),
    );
  }

  final WorkPartyListing listing;
  final DateTime invitedAt;
}

abstract interface class WorkPartyInvitationCursor {}

class WorkPartyInvitationPage {
  const WorkPartyInvitationPage(this.invitations, {this.next});

  final List<WorkPartyInvitation> invitations;
  final WorkPartyInvitationCursor? next;
}

abstract interface class WorkPartyInvitationRepository {
  Future<WorkPartyPublication> publishPrivate(
    String uid,
    String reportId,
    WorkPartyListingCandidate candidate,
  );
  Future<WorkPartyListing?> getPrivate(String id);
  Future<bool> hasOwnInvitation(String uid, String id);
  Future<void> sendInvitation(
    String uid,
    String reportId,
    String id,
    String code,
  );
  Future<WorkPartyInvitationPage> listOwnInvitations(
    String uid, {
    WorkPartyInvitationCursor? after,
  });
}
