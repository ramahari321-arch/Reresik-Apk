import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;

bool validSimulatedDonationAmount(int amount, int target) =>
    target >= 1 && amount >= 1 && amount <= target;

class SimulatedDonation {
  const SimulatedDonation({
    required this.amountRupiah,
    required this.createdAt,
  });

  factory SimulatedDonation.fromFields(Map<String, Object?> fields) {
    final amount = fields['amountRupiah'];
    final date = fields['createdAt'];
    if (fields.length != 3 ||
        fields['uid'] is! String ||
        amount is! int ||
        amount < 1 ||
        date is! Timestamp) {
      throw const FormatException('Catatan simulasi tidak valid.');
    }
    return SimulatedDonation(amountRupiah: amount, createdAt: date.toDate());
  }

  final int amountRupiah;
  final DateTime createdAt;
}

abstract interface class SimulatedDonationRepository {
  Future<SimulatedDonation?> get(String listingId, String uid);
  Future<SimulatedDonation> confirm(
    String listingId,
    String uid,
    int amountRupiah,
  );
}
