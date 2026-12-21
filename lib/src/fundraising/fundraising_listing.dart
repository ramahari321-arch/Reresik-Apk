import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;

import '../report/fundraising_action.dart';
import '../report/work_party_action.dart';

const fundraisingListingLimit = 20;
final _idPattern = RegExp(r'[A-Za-z0-9]{20}');

bool isFundraisingListingId(Object? value) =>
    value is String && _idPattern.matchAsPrefix(value)?.end == value.length;

Map<String, Object> fundraisingListingFields(
  Timestamp deadlineAt,
  String timeZone,
  int targetRupiah,
) => {
  'deadlineAt': deadlineAt,
  'timeZone': timeZone,
  'targetRupiah': targetRupiah,
};

class FundraisingListing {
  const FundraisingListing({
    required this.id,
    required this.deadlineAt,
    required this.timeZone,
    required this.targetRupiah,
  });

  factory FundraisingListing.fromFields(
    String id,
    Map<String, Object?> fields,
  ) {
    final deadline = fields['deadlineAt'];
    final zone = WorkPartyTimeZone.values
        .where((value) => value.label == fields['timeZone'])
        .firstOrNull;
    final target = fields['targetRupiah'];
    if (!isFundraisingListingId(id) ||
        fields.length != 3 ||
        deadline is! Timestamp ||
        zone == null ||
        target is! int ||
        target < 1 ||
        target > fundraisingAmountLimit) {
      throw const FormatException('Ringkasan galang dana tidak valid.');
    }
    return FundraisingListing(
      id: id,
      deadlineAt: deadline.toDate(),
      timeZone: zone,
      targetRupiah: target,
    );
  }

  final String id;
  final DateTime deadlineAt;
  final WorkPartyTimeZone timeZone;
  final int targetRupiah;

  String get deadline => timeZone.formatSchedule(deadlineAt);
}

class FundraisingSharingRejection implements Exception {
  const FundraisingSharingRejection();
}

class FundraisingPublication {
  const FundraisingPublication(this.id, this.listing);

  final String id;
  final FundraisingListing? listing;
}

abstract interface class FundraisingListingRepository {
  String newId();
  Future<FundraisingListing?> get(String id);
  Future<List<FundraisingListing>> listUpcoming(DateTime now);
  Future<FundraisingPublication?> checkPublication(
    String ownerUid,
    String reportId,
  );
  Future<FundraisingPublication> publish(
    String ownerUid,
    String reportId,
    String listingId,
  );
}
