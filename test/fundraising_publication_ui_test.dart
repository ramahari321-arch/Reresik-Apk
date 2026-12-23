import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:reresik/src/home/home_screen.dart';
import 'package:reresik/src/fundraising/fundraising_feed.dart';
import 'package:reresik/src/fundraising/fundraising_listing.dart';
import 'package:reresik/src/report/fundraising_action.dart';
import 'package:reresik/src/report/report.dart';
import 'package:reresik/src/report/report_fundraising_section.dart';
import 'package:reresik/src/report/work_party_action.dart';

import 'support/fake_report_services.dart';

final _now = DateTime.utc(2026, 12, 20);
final _action = FundraisingAction(
  targetRupiah: 50000,
  costBreakdown: [FundraisingCost(description: 'Kantong', amountRupiah: 50000)],
  deadlineAt: DateTime.utc(2027, 1, 1, 3),
  timeZone: WorkPartyTimeZone.wib,
);

SavedReport _report({FundraisingAction? action}) => SavedReport(
  id: 'report-1',
  category: 'Plastik',
  volume: 'Kecil',
  status: reportedStatus,
  description: 'Sampah pribadi',
  location: const ReportLocation(-7.1, 112.1, 10),
  capturedAt: _now,
  createdAt: _now,
  photoPath: 'reports/member/report-1/before.jpg',
  fundraisingAction: action,
);

class _Listings implements FundraisingListingRepository {
  final checks = <String>[];
  final publishes = <String>[];
  final gets = <String>[];
  int lists = 0;
  int ids = 0;
  FundraisingPublication? publication;
  bool failPublish = false;
  List<FundraisingListing> listings = [];

  @override
  String newId() {
    ids++;
    return 'ABCDEFGHIJKLMNOPQRST';
  }

  @override
  Future<FundraisingPublication?> checkPublication(
    String ownerUid,
    String reportId,
  ) async {
    checks.add('$ownerUid/$reportId');
    return publication;
  }

  @override
  Future<FundraisingPublication> publish(
    String ownerUid,
    String reportId,
    String listingId,
  ) async {
    publishes.add(listingId);
    if (failPublish) throw StateError('unknown result');
    return publication = FundraisingPublication(listingId, listings.first);
  }

  @override
  Future<FundraisingListing?> get(String id) async {
    gets.add(id);
    for (final listing in listings) {
      if (listing.id == id) return listing;
    }
    return null;
  }

  @override
  Future<List<FundraisingListing>> listUpcoming(DateTime now) async {
    lists++;
    return listings;
  }
}

Future<void> _section(
  WidgetTester tester,
  _Listings listings, {
  SavedReport? report,
  FakeReportRepository? reports,
  ValueChanged<SavedReport>? onReport,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: ReportFundraisingSection(
            report: report ?? _report(action: _action),
            uid: 'member',
            repository: reports ?? FakeReportRepository(),
            publications: listings,
            onReport: onReport ?? (_) {},
            now: () => _now,
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'saved action never publishes automatically; preview requires explicit confirmation',
    (tester) async {
      final listings = _Listings()
        ..listings = [
          FundraisingListing(
            id: 'ABCDEFGHIJKLMNOPQRST',
            deadlineAt: DateTime.now().add(const Duration(days: 2)),
            timeZone: WorkPartyTimeZone.wib,
            targetRupiah: 50000,
          ),
        ];
      await _section(tester, listings);
      expect(listings.checks, ['member/report-1']);
      expect(listings.publishes, isEmpty);
      await tester.tap(find.text('Terbitkan ringkasan kampanye'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Rincian biaya, foto, dan laporan tetap privat.'),
        findsOneWidget,
      );
      expect(listings.publishes, isEmpty);
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();
      expect(listings.publishes, isEmpty);
      await tester.tap(find.text('Terbitkan ringkasan kampanye'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Konfirmasi terbitkan ringkasan'));
      await tester.pumpAndSettle();
      expect(listings.publishes, ['ABCDEFGHIJKLMNOPQRST']);
      expect(
        find.text('Ringkasan kampanye telah terbit untuk akun lain.'),
        findsOneWidget,
      );
      expect(find.text('Terbitkan ringkasan kampanye'), findsNothing);
    },
  );

  testWidgets('saving private action requires separate publication action', (
    tester,
  ) async {
    final listings = _Listings();
    final reports = FakeReportRepository();
    final saved = _report(action: _action);
    reports.onStartFundraising = (_, _, _) async =>
        (report: saved, conflict: false);
    SavedReport? updated;
    await _section(
      tester,
      listings,
      report: _report(),
      reports: reports,
      onReport: (value) => updated = value,
    );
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
      '50000',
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
    await tester.ensureVisible(find.text('Simpan kampanye privat'));
    await tester.tap(find.text('Simpan kampanye privat'));
    await tester.pumpAndSettle();
    expect(updated, same(saved));
    expect(reports.fundraisingCalls, hasLength(1));
    expect(listings.publishes, isEmpty);
    await _section(tester, listings, report: updated, reports: reports);
    expect(find.text('Terbitkan ringkasan kampanye'), findsOneWidget);
    expect(listings.publishes, isEmpty);
  });

  testWidgets('unknown publication result requires server check before retry', (
    tester,
  ) async {
    final listings = _Listings()..failPublish = true;
    await _section(tester, listings);
    await tester.tap(find.text('Terbitkan ringkasan kampanye'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Konfirmasi terbitkan ringkasan'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Hasil publikasi belum pasti.'), findsOneWidget);
    expect(find.text('Coba terbitkan ulang'), findsOneWidget);
    expect(listings.publishes, hasLength(1));
    listings.publication = const FundraisingPublication(
      'ABCDEFGHIJKLMNOPQRST',
      null,
    );
    await tester.tap(find.text('Segarkan status publikasi'));
    await tester.pumpAndSettle();
    expect(listings.checks, hasLength(2));
    expect(listings.publishes, hasLength(1));
    expect(
      find.text('Ringkasan kampanye telah terbit untuk akun lain.'),
      findsOneWidget,
    );
    expect(find.text('Coba terbitkan ulang'), findsNothing);
  });

  testWidgets(
    'feed and detail expose read-only summaries with manual refresh',
    (tester) async {
      final listing = FundraisingListing(
        id: 'ABCDEFGHIJKLMNOPQRST',
        deadlineAt: DateTime.now().add(const Duration(days: 2)),
        timeZone: WorkPartyTimeZone.wib,
        targetRupiah: 50000,
      );
      final listings = _Listings()..listings = [listing];
      String? opened;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: HomeScreen(
              campaigns: listings,
              onOpenListing: (_) {},
              onOpenCampaign: (id) => opened = id,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(listings.lists, 1);
      expect(find.text('Target Rp50.000'), findsOneWidget);
      expect(find.textContaining('Sampah pribadi'), findsNothing);
      await tester.tap(find.byTooltip('Segarkan'));
      await tester.pumpAndSettle();
      expect(listings.lists, 2);
      await tester.tap(find.text('Target Rp50.000'));
      expect(opened, listing.id);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: FundraisingListingDetail(
              repository: listings,
              id: listing.id,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(listings.gets, [listing.id]);
      expect(
        find.textContaining('Simulasi; belum ada donasi atau pembayaran.'),
        findsOneWidget,
      );
      expect(find.text('Target Rp50.000'), findsOneWidget);
      expect(find.textContaining('Sampah pribadi'), findsNothing);
      expect(find.byType(TextField), findsNothing);
      expect(find.textContaining('Donasi', findRichText: true), findsNothing);
      await tester.tap(find.text('Segarkan ringkasan'));
      await tester.pumpAndSettle();
      expect(listings.gets, [listing.id, listing.id]);
    },
  );
}
