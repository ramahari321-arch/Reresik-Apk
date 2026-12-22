import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reresik/src/fundraising/simulated_disbursement.dart';
import 'package:reresik/src/fundraising/simulated_disbursement_section.dart';
import 'package:material_ui/material_ui.dart';

class _Repository implements SimulatedDisbursementRepository {
  SimulatedDisbursement? saved;
  int writes = 0;
  @override
  Future<SimulatedDisbursement?> get(String reportId) async => saved;
  @override
  Future<SimulatedDisbursement?> record(
    String adminUid,
    String reportId,
  ) async {
    writes++;
    return saved ??= SimulatedDisbursement(
      amountRupiah: 800,
      createdAt: DateTime.utc(2026, 12, 22),
      adminUid: adminUid,
    );
  }
}

void main() {
  test(
    'Catatan pencairan simulasi memuat nominal dan waktu, bukan rekening',
    () {
      final item = SimulatedDisbursement.fromFields({
        'amountRupiah': 125000,
        'createdAt': Timestamp.fromDate(DateTime.utc(2026, 12, 22)),
        'adminUid': 'reviewer',
      });
      expect(item.amountRupiah, 125000);
      expect(item.createdAt, DateTime.utc(2026, 12, 22));
      expect(item.adminUid, 'reviewer');
      expect(
        () => SimulatedDisbursement.fromFields({
          'amountRupiah': 0,
          'createdAt': Timestamp.now(),
          'adminUid': 'reviewer',
        }),
        throwsFormatException,
      );
    },
  );
  testWidgets('Admin mengonfirmasi simulasi, pemilik hanya membaca', (
    tester,
  ) async {
    final repository = _Repository();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SimulatedDisbursementSection(
            reportId: 'owner_report',
            repository: repository,
            adminUid: 'reviewer',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Catat pencairan simulasi'), findsOneWidget);
    expect(repository.writes, 0);
    await tester.tap(find.text('Catat pencairan simulasi'));
    await tester.pumpAndSettle();
    expect(repository.writes, 0);
    await tester.tap(find.text('Konfirmasi catat pencairan simulasi'));
    await tester.pumpAndSettle();
    expect(repository.writes, 1);
    expect(find.textContaining('Tercatat simulasi Rp800'), findsOneWidget);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SimulatedDisbursementSection(
            reportId: 'owner_report',
            repository: repository,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Catat pencairan simulasi'), findsNothing);
    expect(find.textContaining('Tercatat simulasi Rp800'), findsOneWidget);
  });
}
