import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:reresik/src/fundraising/fundraising_feed.dart';
import 'package:reresik/src/fundraising/fundraising_listing.dart';
import 'package:reresik/src/fundraising/simulated_donation.dart';
import 'package:reresik/src/report/work_party_action.dart';

const _id = 'ABCDEFGHIJKLMNOPQRST';
const _uid = 'donor';

class _Listings implements FundraisingListingRepository {
  final listing = FundraisingListing(
    id: _id,
    deadlineAt: DateTime.now().add(const Duration(days: 2)),
    timeZone: WorkPartyTimeZone.wib,
    targetRupiah: 50000,
  );

  @override
  Future<FundraisingListing?> get(String id) async => listing;

  @override
  String newId() => _id;

  @override
  Future<List<FundraisingListing>> listUpcoming(DateTime now) async => [
    listing,
  ];

  @override
  Future<FundraisingPublication?> checkPublication(
    String ownerUid,
    String reportId,
  ) async => null;

  @override
  Future<FundraisingPublication> publish(
    String ownerUid,
    String reportId,
    String listingId,
  ) async => FundraisingPublication(_id, listing);
}

class _Donations implements SimulatedDonationRepository {
  final gets = <String>[];
  final confirms = <int>[];
  SimulatedDonation? stored;
  bool uncertain = false;

  @override
  Future<SimulatedDonation?> get(String listingId, String uid) async {
    gets.add('$listingId/$uid');
    return stored;
  }

  @override
  Future<SimulatedDonation> confirm(
    String listingId,
    String uid,
    int amountRupiah,
  ) async {
    confirms.add(amountRupiah);
    stored = SimulatedDonation(
      amountRupiah: amountRupiah,
      createdAt: DateTime.now(),
    );
    if (uncertain) throw StateError('unknown result');
    return stored!;
  }
}

Future<void> _open(
  WidgetTester tester,
  _Listings listings,
  _Donations donations,
) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: FundraisingListingDetail(
          repository: listings,
          id: _id,
          donations: donations,
          uid: _uid,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'invalid nominal rejected; preview explicit; confirm once and show server result',
    (tester) async {
      final listings = _Listings();
      final donations = _Donations();
      await _open(tester, listings, donations);
      expect(donations.gets, ['$_id/$_uid']);
      expect(donations.confirms, isEmpty);

      final amount = find.byType(TextField);
      await tester.enterText(amount, '0');
      await tester.tap(find.text('Lanjut simulasi donasi'));
      await tester.pumpAndSettle();
      expect(find.text('Nominal atau kampanye tidak valid.'), findsOneWidget);
      await tester.enterText(amount, '50001');
      await tester.tap(find.text('Lanjut simulasi donasi'));
      await tester.pumpAndSettle();
      expect(donations.confirms, isEmpty);
      expect(find.text('Konfirmasi donasi simulasi'), findsNothing);

      await tester.enterText(amount, '25000');
      await tester.tap(find.text('Lanjut simulasi donasi'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Konfirmasi donasi simulasi Rp25.000.'),
        findsOneWidget,
      );
      expect(donations.confirms, isEmpty);
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();
      expect(donations.confirms, isEmpty);

      await tester.tap(find.text('Lanjut simulasi donasi'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Konfirmasi donasi simulasi'));
      await tester.pumpAndSettle();
      expect(donations.confirms, [25000]);
      expect(
        find.text('Donasi simulasi tercatat. Tidak ada pembayaran nyata.'),
        findsOneWidget,
      );
      expect(
        find.text('Simulasi Anda: Rp25.000. Tidak ada uang berpindah.'),
        findsOneWidget,
      );
      expect(find.text('Lanjut simulasi donasi'), findsNothing);

      await tester.pumpWidget(const SizedBox.shrink());
      await _open(tester, listings, donations);
      expect(donations.gets, ['$_id/$_uid', '$_id/$_uid']);
      expect(
        find.text('Simulasi Anda: Rp25.000. Tidak ada uang berpindah.'),
        findsOneWidget,
      );
      expect(find.text('Lanjut simulasi donasi'), findsNothing);
      expect(donations.confirms, [25000]);
    },
  );

  testWidgets(
    'uncertain confirmation can check server without repeating donation',
    (tester) async {
      final donations = _Donations()..uncertain = true;
      await _open(tester, _Listings(), donations);
      await tester.enterText(find.byType(TextField), '1000');
      await tester.tap(find.text('Lanjut simulasi donasi'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Konfirmasi donasi simulasi'));
      await tester.pumpAndSettle();
      expect(donations.confirms, [1000]);
      expect(
        find.text(
          'Hasil belum pasti. Periksa status server sebelum mencoba lagi.',
        ),
        findsOneWidget,
      );
      await tester.ensureVisible(find.text('Segarkan status donasi'));
      await tester.pump();
      await tester.tap(find.text('Segarkan status donasi'));
      await tester.pumpAndSettle();
      expect(donations.gets, ['$_id/$_uid', '$_id/$_uid']);
      expect(
        find.text('Simulasi Anda: Rp1.000. Tidak ada uang berpindah.'),
        findsOneWidget,
      );
      expect(find.text('Lanjut simulasi donasi'), findsNothing);
      expect(donations.confirms, [1000]);
    },
  );
}
