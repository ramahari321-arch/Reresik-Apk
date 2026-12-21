import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;

import 'fundraising_listing.dart';

const simulatedDonationHistoryPageSize = 20;

class SimulatedDonationHistoryItem {
  const SimulatedDonationHistoryItem({
    required this.listingId,
    required this.amountRupiah,
    required this.createdAt,
  });

  factory SimulatedDonationHistoryItem.fromFields(
    String listingId,
    Map<String, Object?> fields,
  ) {
    final amount = fields['amountRupiah'];
    final time = fields['createdAt'];
    if (!isFundraisingListingId(listingId) ||
        fields.length != 2 ||
        amount is! int ||
        amount < 1 ||
        time is! Timestamp) {
      throw const FormatException('Riwayat donasi simulasi tidak valid.');
    }
    return SimulatedDonationHistoryItem(
      listingId: listingId,
      amountRupiah: amount,
      createdAt: time.toDate(),
    );
  }

  final String listingId;
  final int amountRupiah;
  final DateTime createdAt;
}

abstract interface class SimulatedDonationHistoryCursor {}

class SimulatedDonationHistoryPage {
  const SimulatedDonationHistoryPage(this.items, this.next);
  final List<SimulatedDonationHistoryItem> items;
  final SimulatedDonationHistoryCursor? next;
}

abstract interface class SimulatedDonationHistoryRepository {
  Future<SimulatedDonationHistoryPage> list(
    String uid, {
    SimulatedDonationHistoryCursor? after,
  });
}
