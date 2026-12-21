import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reresik/src/fundraising/simulated_donation_history.dart';

void main() {
  test('riwayat terikat ID kampanye, nominal, waktu dan tidak membawa UID', () {
    final at = Timestamp.fromDate(DateTime.utc(2026, 12, 21));
    final item = SimulatedDonationHistoryItem.fromFields('A' * 20, {
      'amountRupiah': 12000,
      'createdAt': at,
    });
    expect(item.listingId, 'A' * 20);
    expect(item.amountRupiah, 12000);
    expect(item.createdAt, at.toDate());
    expect(
      () => SimulatedDonationHistoryItem.fromFields('A' * 20, {
        'amountRupiah': 12000,
        'createdAt': at,
        'uid': 'leak',
      }),
      throwsFormatException,
    );
  });
}
