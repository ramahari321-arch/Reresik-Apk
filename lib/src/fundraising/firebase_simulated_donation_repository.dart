import 'package:cloud_firestore/cloud_firestore.dart';

import 'fundraising_listing.dart';
import 'fundraising_progress.dart';
import 'simulated_donation.dart';

class FirebaseSimulatedDonationRepository
    implements SimulatedDonationRepository {
  const FirebaseSimulatedDonationRepository(this._firestore);

  final FirebaseFirestore _firestore;

  DocumentReference<Map<String, dynamic>> _donation(
    String listingId,
    String uid,
  ) {
    if (!isFundraisingListingId(listingId) ||
        uid.isEmpty ||
        uid.contains('/')) {
      throw ArgumentError('ID kampanye atau akun tidak valid.');
    }
    return _firestore
        .collection('fundraisingListings')
        .doc(listingId)
        .collection('simulatedDonations')
        .doc(uid);
  }

  Future<SimulatedDonation?> _read(String listingId, String uid) async {
    final snapshot = await _donation(
      listingId,
      uid,
    ).get(const GetOptions(source: Source.server));
    if (snapshot.metadata.isFromCache || snapshot.metadata.hasPendingWrites) {
      throw StateError('Konfirmasi server belum tersedia.');
    }
    final data = snapshot.data();
    if (data == null) return null;
    if (data['uid'] != uid) throw const FormatException('Donatur tidak cocok.');
    return SimulatedDonation.fromFields(data);
  }

  @override
  Future<SimulatedDonation?> get(String listingId, String uid) =>
      _read(listingId, uid);

  @override
  Future<SimulatedDonation> confirm(
    String listingId,
    String uid,
    int amountRupiah,
  ) async {
    final listing = _firestore.collection('fundraisingListings').doc(listingId);
    final donation = _donation(listingId, uid);
    final history = _firestore
        .collection('users')
        .doc(uid)
        .collection('simulatedDonationHistory')
        .doc(listingId);
    Object? failure;
    try {
      await _firestore.runTransaction<void>((transaction) async {
        final existing = await transaction.get(donation);
        if (existing.exists) return;
        final campaign = await transaction.get(listing);
        final fields = campaign.data();
        final target = fields?['targetRupiah'];
        final deadline = fields?['deadlineAt'];
        final oldTotal = fields?['donatedRupiah'] ?? 0;
        final oldCount = fields?['donationCount'] ?? 0;
        if (target is! int ||
            deadline is! Timestamp ||
            oldTotal is! int ||
            oldCount is! int ||
            !deadline.toDate().isAfter(DateTime.now()) ||
            !validSimulatedDonationAmount(amountRupiah, target)) {
          throw StateError('Kampanye atau nominal tidak tersedia.');
        }
        if (fields != null &&
            (fields.containsKey('donatedRupiah') ||
                fields.containsKey('donationCount'))) {
          if (!fields.containsKey('donatedRupiah') ||
              !fields.containsKey('donationCount')) {
            throw StateError('Progres kampanye tidak lengkap.');
          }
          FundraisingProgress.fromFields(fields);
        }
        transaction.set(donation, {
          'uid': uid,
          'amountRupiah': amountRupiah,
          'createdAt': FieldValue.serverTimestamp(),
        });
        transaction.set(history, {
          'amountRupiah': amountRupiah,
          'createdAt': FieldValue.serverTimestamp(),
        });
        transaction.update(listing, {
          'donatedRupiah': oldTotal + amountRupiah,
          'donationCount': oldCount + 1,
        });
      });
    } catch (error) {
      failure = error;
    }
    final confirmed = await _read(listingId, uid);
    if (confirmed != null) return confirmed;
    throw failure ??
        StateError('Hasil donasi simulasi belum dikonfirmasi server.');
  }
}
