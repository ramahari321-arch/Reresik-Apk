import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:reresik/src/report/fundraising_action.dart';
import 'package:reresik/src/report/report.dart';
import 'package:reresik/src/report/report_fundraising_section.dart';
import 'package:reresik/src/report/work_party_action.dart';

import 'support/fake_report_services.dart';

final _now = DateTime.utc(2026, 12, 20);

SavedReport _report({
  WorkPartyAction? action,
  FundraisingAction? fundraisingAction,
}) => SavedReport(
  id: 'report-1',
  category: 'Plastik',
  volume: 'Kecil',
  status: reportedStatus,
  description: 'Sampah',
  location: const ReportLocation(-7.1, 112.1, 10),
  capturedAt: _now,
  createdAt: _now,
  photoPath: 'reports/member/report-1/before.jpg',
  action: action,
  fundraisingAction: fundraisingAction,
);

final _campaign = FundraisingAction(
  targetRupiah: 50000,
  costBreakdown: [FundraisingCost(description: 'Kantong', amountRupiah: 50000)],
  deadlineAt: DateTime.utc(2027, 1, 1, 3),
  timeZone: WorkPartyTimeZone.wib,
);

Future<void> _show(
  WidgetTester tester,
  FakeReportRepository repository, {
  SavedReport? report,
  ValueChanged<SavedReport>? onReport,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: ReportFundraisingSection(
            report: report ?? _report(),
            uid: 'member',
            repository: repository,
            onReport: onReport ?? (_) {},
            now: () => _now,
          ),
        ),
      ),
    ),
  );
}

Future<void> _fill(WidgetTester tester, {String cost = '50000'}) async {
  await tester.tap(find.text('Mulai galang dana'));
  await tester.pumpAndSettle();
  await tester.enterText(
    find.widgetWithText(TextFormField, 'Target rupiah'),
    '50000',
  );
  await tester.enterText(
    find.widgetWithText(TextFormField, 'Rincian biaya 1'),
    'Kantong',
  );
  await tester.enterText(
    find.widgetWithText(TextFormField, 'Nominal rincian 1 (rupiah)'),
    cost,
  );
  tester
          .widget<TextFormField>(
            find.widgetWithText(TextFormField, 'Batas tanggal'),
          )
          .controller!
          .text =
      '01-01-2027';
  tester
          .widget<TextFormField>(
            find.widgetWithText(TextFormField, 'Batas jam'),
          )
          .controller!
          .text =
      '10:00';
  await tester.ensureVisible(find.text('Zona waktu'));
  await tester.tap(find.text('Zona waktu'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('WIB').last);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('rejects cost sum different from target before repository call', (
    tester,
  ) async {
    final repository = FakeReportRepository();
    await _show(tester, repository);
    await _fill(tester, cost: '40000');
    await tester.ensureVisible(find.text('Simpan kampanye privat'));
    await tester.tap(find.text('Simpan kampanye privat'));
    await tester.pumpAndSettle();

    expect(
      find.textContaining('total rincian harus sama dengan target'),
      findsOneWidget,
    );
    expect(repository.fundraisingCalls, isEmpty);
  });

  testWidgets('valid campaign saves and reports persisted result', (
    tester,
  ) async {
    final repository = FakeReportRepository();
    final saved = _report(fundraisingAction: _campaign);
    repository.onStartFundraising = (_, _, _) async =>
        (report: saved, conflict: false);
    SavedReport? updated;
    await _show(tester, repository, onReport: (report) => updated = report);
    await _fill(tester);
    await tester.ensureVisible(find.text('Simpan kampanye privat'));
    await tester.tap(find.text('Simpan kampanye privat'));
    await tester.pumpAndSettle();

    expect(repository.fundraisingCalls, hasLength(1));
    final call = repository.fundraisingCalls.single;
    expect((call.uid, call.id), ('member', 'report-1'));
    expect(call.action.targetRupiah, 50000);
    expect(call.action.costBreakdown.single.description, 'Kantong');
    expect(call.action.deadlineAt, DateTime.utc(2027, 1, 1, 3));
    expect(updated, same(saved));
    await _show(tester, repository, report: updated);
    expect(find.text('Target\nRp50.000'), findsOneWidget);
  });

  testWidgets('conflicting work party result hides campaign controls', (
    tester,
  ) async {
    final repository = FakeReportRepository();
    final workParty = WorkPartyAction(
      scheduledAt: DateTime.utc(2027, 1, 1),
      timeZone: WorkPartyTimeZone.wib,
      meetingPoint: 'Balai warga',
      volunteerQuota: 5,
    );
    final saved = _report(action: workParty);
    repository.onStartFundraising = (_, _, _) async =>
        (report: saved, conflict: true);
    SavedReport? updated;
    await _show(tester, repository, onReport: (report) => updated = report);
    await _fill(tester);
    await tester.ensureVisible(find.text('Simpan kampanye privat'));
    await tester.tap(find.text('Simpan kampanye privat'));
    await tester.pumpAndSettle();

    expect(updated, same(saved));
    await _show(tester, repository, report: saved);
    expect(find.text('Mulai galang dana'), findsNothing);
    expect(find.text('Simpan kampanye privat'), findsNothing);
    expect(find.text('Galang dana'), findsNothing);
  });

  testWidgets('persisted campaign shows summary without work party controls', (
    tester,
  ) async {
    await _show(
      tester,
      FakeReportRepository(),
      report: _report(fundraisingAction: _campaign),
    );

    expect(find.text('Galang dana'), findsOneWidget);
    expect(
      find.text('Simulasi: belum menerima donasi atau pembayaran.'),
      findsOneWidget,
    );
    expect(find.text('Target\nRp50.000'), findsOneWidget);
    expect(find.text('Batas waktu\n1 Jan 2027, 10:00 WIB'), findsOneWidget);
    expect(find.text('Kantong: Rp50.000'), findsOneWidget);
    expect(find.text('Mulai galang dana'), findsNothing);
    expect(find.text('Simpan kampanye privat'), findsNothing);
    expect(find.text('Mulai kerja bakti'), findsNothing);
  });
}
