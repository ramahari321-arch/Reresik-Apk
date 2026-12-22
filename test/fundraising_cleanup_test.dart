import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:reresik/src/report/fundraising_action.dart';
import 'package:reresik/src/report/report.dart';
import 'package:reresik/src/report/report_cleanup_section.dart';
import 'package:reresik/src/report/work_party_action.dart';

import 'support/fake_report_services.dart';

void main() {
  testWidgets('unpublished campaign cannot prepare cleanup evidence', (
    tester,
  ) async {
    final report = SavedReport(
      id: 'member_report',
      category: 'Plastik',
      volume: 'Kecil',
      status: actionInProgressStatus,
      description: 'Sampah',
      location: const ReportLocation(-7.1, 112.1, 10),
      capturedAt: DateTime.utc(2026, 12, 20),
      createdAt: DateTime.utc(2026, 12, 20),
      photoPath: 'reports/member/member_report/before.jpg',
      fundraisingAction: FundraisingAction(
        targetRupiah: 10000,
        costBreakdown: [
          FundraisingCost(description: 'Kantong', amountRupiah: 10000),
        ],
        deadlineAt: DateTime.utc(2027, 1, 20),
        timeZone: WorkPartyTimeZone.wib,
      ),
    );
    final repository = FakeReportRepository();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ReportCleanupSection(
            report: report,
            uid: 'member',
            attempt: CleanupEvidenceAttempt(),
            services: fakeReportServices(repository: repository),
            onReport: (_) {},
          ),
        ),
      ),
    );
    expect(find.text('Ambil bukti pembersihan'), findsNothing);
  });
  testWidgets(
    'published campaign can prepare cleanup evidence without work party schedule',
    (tester) async {
      final report = SavedReport(
        id: 'member_report',
        category: 'Plastik',
        volume: 'Kecil',
        status: actionInProgressStatus,
        description: 'Sampah',
        location: const ReportLocation(-7.1, 112.1, 10),
        capturedAt: DateTime.utc(2026, 12, 20),
        createdAt: DateTime.utc(2026, 12, 20),
        photoPath: 'reports/member/member_report/before.jpg',
        fundraisingAction: FundraisingAction(
          targetRupiah: 10000,
          costBreakdown: [
            FundraisingCost(description: 'Kantong', amountRupiah: 10000),
          ],
          deadlineAt: DateTime.utc(2027, 1, 20),
          timeZone: WorkPartyTimeZone.wib,
        ),
        fundraisingListingId: 'ABCDEFGHIJKLMNOPQRST',
        fundraisingPublishedAt: DateTime.utc(2026, 12, 20),
      );
      final repository = FakeReportRepository();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ReportCleanupSection(
              report: report,
              uid: 'member',
              attempt: CleanupEvidenceAttempt(),
              services: fakeReportServices(repository: repository),
              onReport: (_) {},
            ),
          ),
        ),
      );
      expect(find.text('Ambil bukti pembersihan'), findsOneWidget);
    },
  );
}
