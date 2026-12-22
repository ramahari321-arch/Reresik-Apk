import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;

class SimulatedDisbursement {
  const SimulatedDisbursement({
    required this.amountRupiah,
    required this.createdAt,
    required this.adminUid,
  });

  factory SimulatedDisbursement.fromFields(Map<String, Object?> fields) {
    final amount = fields['amountRupiah'];
    final time = fields['createdAt'];
    final admin = fields['adminUid'];
    if (fields.length != 3 ||
        amount is! int ||
        amount < 1 ||
        time is! Timestamp ||
        admin is! String ||
        admin.isEmpty) {
      throw const FormatException('Catatan pencairan simulasi tidak valid.');
    }
    return SimulatedDisbursement(
      amountRupiah: amount,
      createdAt: time.toDate().toUtc(),
      adminUid: admin,
    );
  }

  final int amountRupiah;
  final DateTime createdAt;
  final String adminUid;
}

abstract interface class SimulatedDisbursementRepository {
  Future<SimulatedDisbursement?> get(String reportId);
  Future<SimulatedDisbursement?> record(String adminUid, String reportId);
}
