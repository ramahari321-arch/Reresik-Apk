import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reresik/src/fundraising/fundraising_listing.dart';
import 'package:reresik/src/report/work_party_action.dart';

void main() {
  final deadline = Timestamp.fromDate(DateTime.utc(2027, 1, 2));

  test('listing accepts exact published summary', () {
    final fields = fundraisingListingFields(deadline, 'WIB', 12000);
    expect(
      fields.keys,
      containsAll(['deadlineAt', 'timeZone', 'targetRupiah']),
    );
    expect(fields.length, 3);
    final listing = FundraisingListing.fromFields('A' * 20, fields);
    expect(listing.deadlineAt, deadline.toDate());
    expect(listing.timeZone, WorkPartyTimeZone.wib);
    expect(listing.targetRupiah, 12000);
  });

  test('listing rejects extra fields and invalid amounts', () {
    final fields = fundraisingListingFields(deadline, 'WIB', 12000);
    expect(
      () => FundraisingListing.fromFields('A' * 20, {...fields, 'uid': 'x'}),
      throwsFormatException,
    );
    expect(
      () => FundraisingListing.fromFields('A' * 20, {
        ...fields,
        'targetRupiah': 0,
      }),
      throwsFormatException,
    );
    expect(
      () => FundraisingListing.fromFields('bad', fields),
      throwsFormatException,
    );
  });
}
