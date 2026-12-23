import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:reresik/src/fundraising/fundraising_feed.dart';
import 'package:reresik/src/fundraising/fundraising_listing.dart';
import 'package:reresik/src/fundraising/fundraising_progress.dart';
import 'package:reresik/src/fundraising/simulated_donation.dart';
import 'package:reresik/src/report/work_party_action.dart';
import 'package:reresik/src/ui/count_up.dart';

const _id = 'ABCDEFGHIJKLMNOPQRST';
const _uid = 'donor';

class _Listings implements FundraisingListingRepository {
  int reads = 0;
  Duration delay = Duration.zero;
  FundraisingListing listing = FundraisingListing(
    id: _id,
    deadlineAt: DateTime.now().add(const Duration(days: 2)),
    timeZone: WorkPartyTimeZone.wib,
    targetRupiah: 50000,
  );

  @override
  Future<FundraisingListing?> get(String id) async {
    reads++;
    if (delay > Duration.zero) await Future<void>.delayed(delay);
    return listing;
  }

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

  testWidgets('Angka naik saat dibuka, lalu bertambah setelah berdonasi', (
    tester,
  ) async {
    FundraisingListing listing(int total) => FundraisingListing(
      id: _id,
      deadlineAt: DateTime.now().add(const Duration(days: 3)),
      timeZone: WorkPartyTimeZone.wib,
      targetRupiah: 500000,
      progress: FundraisingProgress.fromFields({
        'donatedRupiah': total,
        'donationCount': 1,
      }),
    );
    final listings = _Listings()..listing = listing(200000);
    int shown() {
      final text = tester.widget<Text>(
        find.descendant(of: find.byType(CountUp), matching: find.byType(Text)),
      );
      // Assistive technology never hears the numbers in between.
      expect(text.semanticsLabel, startsWith('Rp'));
      return int.parse(text.data!.replaceAll(RegExp('[^0-9]'), ''));
    }

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FundraisingListingDetail(
            repository: listings,
            id: _id,
            donations: _Donations(),
            uid: _uid,
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pump(const Duration(milliseconds: 150));
    expect(shown(), allOf(greaterThan(0), lessThan(200000)));
    await tester.pumpAndSettle();
    expect(shown(), 200000);

    listings
      ..listing = listing(225000)
      ..delay = const Duration(milliseconds: 100);
    Future<void> tap(String text) async {
      await tester.ensureVisible(find.text(text));
      await tester.pump();
      await tester.tap(find.text(text));
      await tester.pump();
    }

    await tap('Rp25rb');
    await tap('Lanjut simulasi donasi');
    await tester.pumpAndSettle();
    await tap('Konfirmasi donasi simulasi');
    await tester.pump(const Duration(milliseconds: 50));
    expect(shown(), 200000); // The loading bar is on screen now.
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));
    // Continues from the old total instead of starting over.
    expect(shown(), inInclusiveRange(200000, 225000));
    expect(find.text('+Rp25.000'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(shown(), 225000);
  });

  testWidgets('Tanpa animasi, angka akhir langsung tampil', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: CountUp(325000, format: (value) => 'Rp$value'),
        ),
      ),
    );
    expect(find.text('Rp325000'), findsOneWidget);
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('Kembali ke aplikasi memuat ulang total yang basi saja', (
    tester,
  ) async {
    final listings = _Listings();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FundraisingListingDetail(repository: listings, id: _id),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(listings.reads, 1);
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();
    // Still fresh, so switching apps briefly costs no extra read.
    expect(listings.reads, 1);
  });
}
