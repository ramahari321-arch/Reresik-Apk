import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:reresik/src/fundraising/my_simulated_donations.dart';
import 'package:reresik/src/fundraising/simulated_donation_history.dart';

class _Cursor implements SimulatedDonationHistoryCursor {}

class _History implements SimulatedDonationHistoryRepository {
  final calls = <(String, SimulatedDonationHistoryCursor?)>[];
  final results = <Object>[];

  @override
  Future<SimulatedDonationHistoryPage> list(
    String uid, {
    SimulatedDonationHistoryCursor? after,
  }) async {
    calls.add((uid, after));
    final result = results.removeAt(0);
    if (result is Exception) throw result;
    return result as SimulatedDonationHistoryPage;
  }
}

Future<void> _show(
  WidgetTester tester,
  _History history, {
  required ValueChanged<String> onOpen,
  required VoidCallback onBack,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: MySimulatedDonations(
          uid: 'owner-1',
          repository: history,
          onOpen: onOpen,
          onBack: onBack,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('shows owner history, legacy note, and opens selected listing', (
    tester,
  ) async {
    final history = _History()
      ..results.add(
        SimulatedDonationHistoryPage([
          SimulatedDonationHistoryItem(
            listingId: 'listing-one',
            amountRupiah: 12500,
            createdAt: DateTime(2026, 12, 20, 9),
          ),
          SimulatedDonationHistoryItem(
            listingId: 'listing-two',
            amountRupiah: 3000,
            createdAt: DateTime(2026, 12, 21, 10),
          ),
        ], null),
      );
    final opened = <String>[];
    var backs = 0;
    await _show(tester, history, onOpen: opened.add, onBack: () => backs++);

    expect(history.calls, [('owner-1', null)]);
    expect(find.text('Simulasi Rp12.500'), findsOneWidget);
    expect(find.text('Simulasi Rp3.000'), findsOneWidget);
    expect(
      find.textContaining('Kampanye listing-one · 20 Des 2026'),
      findsOneWidget,
    );
    expect(
      find.textContaining('Kampanye listing-two · 21 Des 2026'),
      findsOneWidget,
    );
    expect(
      find.textContaining('Catatan lama tetap dapat dilihat'),
      findsOneWidget,
    );
    expect(find.byType(TextField), findsNothing);
    expect(find.text('Konfirmasi donasi simulasi'), findsNothing);

    await tester.tap(find.text('Simulasi Rp3.000'));
    expect(opened, ['listing-two']);
    await tester.tap(find.text('Kembali ke laporan saya'));
    expect(backs, 1);
  });

  testWidgets('refresh replaces history; pagination appends next page', (
    tester,
  ) async {
    final cursor = _Cursor();
    final history = _History()
      ..results.addAll([
        SimulatedDonationHistoryPage([
          SimulatedDonationHistoryItem(
            listingId: 'old',
            amountRupiah: 100,
            createdAt: DateTime(2026),
          ),
        ], null),
        SimulatedDonationHistoryPage([
          SimulatedDonationHistoryItem(
            listingId: 'new',
            amountRupiah: 200,
            createdAt: DateTime(2026),
          ),
        ], cursor),
        SimulatedDonationHistoryPage([
          SimulatedDonationHistoryItem(
            listingId: 'next',
            amountRupiah: 300,
            createdAt: DateTime(2026),
          ),
        ], null),
      ]);
    await _show(tester, history, onOpen: (_) {}, onBack: () {});
    await tester.tap(find.text('Segarkan riwayat'));
    await tester.pumpAndSettle();
    expect(find.text('Simulasi Rp100'), findsNothing);
    expect(find.text('Simulasi Rp200'), findsOneWidget);
    expect(find.text('Muat riwayat berikutnya'), findsOneWidget);

    await tester.tap(find.text('Muat riwayat berikutnya'));
    await tester.pumpAndSettle();
    expect(history.calls, [
      ('owner-1', null),
      ('owner-1', null),
      ('owner-1', cursor),
    ]);
    expect(find.text('Simulasi Rp200'), findsOneWidget);
    expect(find.text('Simulasi Rp300'), findsOneWidget);
    expect(find.text('Muat riwayat berikutnya'), findsNothing);
  });

  testWidgets('failed load shows error and refresh retries', (tester) async {
    final history = _History()
      ..results.addAll([
        StateError('offline'),
        const SimulatedDonationHistoryPage([], null),
      ]);
    await _show(tester, history, onOpen: (_) {}, onBack: () {});
    expect(find.text('Riwayat belum dapat dimuat.'), findsOneWidget);
    expect(find.text('Belum ada catatan simulasi baru.'), findsNothing);

    await tester.tap(find.text('Segarkan riwayat'));
    await tester.pumpAndSettle();
    expect(history.calls, [('owner-1', null), ('owner-1', null)]);
    expect(find.text('Riwayat belum dapat dimuat.'), findsNothing);
    expect(find.text('Belum ada catatan simulasi baru.'), findsOneWidget);
  });
}
