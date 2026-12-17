import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;

import '../report/work_party_action.dart';

const workPartyListingLimit = 20;
final _listingIdPattern = RegExp(r'[A-Za-z0-9]{20}');

bool isWorkPartyListingId(Object? value) =>
    value is String &&
    _listingIdPattern.matchAsPrefix(value)?.end == value.length;

enum WorkPartyArea {
  yogyakarta('yogyakarta', 'Kota Yogyakarta'),
  sleman('sleman', 'Kabupaten Sleman'),
  bantul('bantul', 'Kabupaten Bantul'),
  kulonProgo('kulon_progo', 'Kabupaten Kulon Progo'),
  gunungkidul('gunungkidul', 'Kabupaten Gunungkidul'),
  outsideDiy('outside_diy', 'Di luar DI Yogyakarta');

  const WorkPartyArea(this.code, this.label);

  final String code;
  final String label;
}

Map<String, Object> workPartyListingFields(
  Timestamp scheduledAt,
  String timeZone,
  WorkPartyArea area,
) => {'scheduledAt': scheduledAt, 'timeZone': timeZone, 'areaCode': area.code};

class WorkPartyListing {
  const WorkPartyListing({
    required this.id,
    required this.scheduledAt,
    required this.timeZone,
    required this.area,
  });

  factory WorkPartyListing.fromFields(String id, Map<String, Object?> fields) {
    final scheduledAt = fields['scheduledAt'];
    final timeZone = WorkPartyTimeZone.values
        .where((zone) => zone.label == fields['timeZone'])
        .firstOrNull;
    final area = WorkPartyArea.values
        .where((area) => area.code == fields['areaCode'])
        .firstOrNull;
    if (!isWorkPartyListingId(id) ||
        fields.length != 3 ||
        scheduledAt is! Timestamp ||
        timeZone == null ||
        area == null) {
      throw const FormatException('Ringkasan kerja bakti tidak valid.');
    }
    return WorkPartyListing(
      id: id,
      scheduledAt: scheduledAt.toDate(),
      timeZone: timeZone,
      area: area,
    );
  }

  final String id;
  final DateTime scheduledAt;
  final WorkPartyTimeZone timeZone;
  final WorkPartyArea area;

  String get schedule => timeZone.formatSchedule(scheduledAt);
}

typedef WorkPartyListingCandidate = ({String id, WorkPartyArea area});

class WorkPartySharingRejection implements Exception {
  const WorkPartySharingRejection();
}

/// A server-confirmed report pointer. A null listing means it was withdrawn.
class WorkPartyPublication {
  const WorkPartyPublication(
    this.id,
    this.listing, {
    this.invitationOnly = false,
  });

  final String id;
  final WorkPartyListing? listing;
  final bool invitationOnly;
}

abstract interface class WorkPartyListingRepository {
  String newId();
  Future<WorkPartyListing?> get(String id);
  Future<List<WorkPartyListing>> listUpcoming(DateTime now);
  Future<WorkPartyPublication?> checkPublication(String uid, String reportId);
  Future<WorkPartyPublication> publish(
    String uid,
    String reportId,
    WorkPartyListingCandidate candidate,
  );
  Future<void> withdraw(String uid, String reportId, String listingId);
}
