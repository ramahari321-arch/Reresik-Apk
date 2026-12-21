import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;

import '../report/fundraising_action.dart';
import '../report/work_party_action.dart';
import 'fundraising_progress.dart';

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
  'donatedRupiah': 0,
  'donationCount': 0,
};

class FundraisingListing {
  const FundraisingListing({
    required this.id,
    required this.deadlineAt,
    required this.timeZone,
    required this.targetRupiah,
    this.progress,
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
        !{3, 5}.contains(fields.length) ||
        deadline is! Timestamp ||
        zone == null ||
        target is! int ||
        target < 1 ||
        target > fundraisingAmountLimit) {
      throw const FormatException('Ringkasan galang dana tidak valid.');
    }
    FundraisingProgress? progress;
    if (fields.length == 5) {
      if (!fields.keys.toSet().containsAll({
        'deadlineAt',
        'timeZone',
        'targetRupiah',
        'donatedRupiah',
        'donationCount',
      })) {
        throw const FormatException('Ringkasan galang dana tidak valid.');
      }
      progress = FundraisingProgress.fromFields(fields);
    } else if (fields.keys.any(
      (key) =>
          key != 'deadlineAt' && key != 'timeZone' && key != 'targetRupiah',
    )) {
      throw const FormatException('Ringkasan galang dana tidak valid.');
    }
    return FundraisingListing(
      id: id,
      deadlineAt: deadline.toDate(),
      timeZone: zone,
      targetRupiah: target,
      progress: progress,
    );
  }

  final String id;
  final DateTime deadlineAt;
  final WorkPartyTimeZone timeZone;
  final int targetRupiah;
  final FundraisingProgress? progress;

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
