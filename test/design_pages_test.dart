import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:reresik/main.dart';
import 'package:reresik/src/account/account_summary.dart';
import 'package:reresik/src/auth/auth_service.dart';
import 'package:reresik/src/fundraising/fundraising_listing.dart';
import 'package:reresik/src/fundraising/fundraising_progress.dart';
import 'package:reresik/src/fundraising/simulated_donation_history.dart';
import 'package:reresik/src/home/home_screen.dart';
import 'package:reresik/src/notification/app_notification.dart';
import 'package:reresik/src/notification/push_service.dart';
import 'package:reresik/src/report/report.dart';
import 'package:reresik/src/report/work_party_action.dart';
import 'package:reresik/src/sharing/work_party_enrollment.dart';
import 'package:reresik/src/sharing/work_party_listing.dart';
import 'package:reresik/src/ui/format.dart';

import 'support/fake_auth_service.dart';
import 'support/fake_report_services.dart';

import 'package:reresik/src/report/report_detail_screen.dart';

const _user = ReresikUser(
  uid: 'member',
  email: 'sinta@example.test',
  name: 'Sinta Dewi',
);

final _now = DateTime.now();

WorkPartyListing _listing(String letter, int days, WorkPartyArea area) =>
    WorkPartyListing(
      id: letter * 20,
      scheduledAt: _now.add(Duration(days: days, hours: 1)),
      timeZone: WorkPartyTimeZone.wib,
      area: area,
    );

class _Listings implements WorkPartyListingRepository {
  final items = [
    _listing('a', 1, WorkPartyArea.sleman),
    _listing('b', 2, WorkPartyArea.bantul),
  ];
  bool fails = false;

  @override
  Future<List<WorkPartyListing>> listUpcoming(DateTime now) async =>
      fails ? throw StateError('offline') : items;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Campaigns implements FundraisingListingRepository {
  @override
  Future<List<FundraisingListing>> listUpcoming(DateTime now) async => [
    FundraisingListing(
      id: 'c' * 20,
      deadlineAt: _now.add(const Duration(days: 3, hours: 1)),
      timeZone: WorkPartyTimeZone.wib,
      targetRupiah: 500000,
      progress: FundraisingProgress.fromFields(const {
        'donatedRupiah': 325000,
        'donationCount': 9,
      }),
    ),
  ];
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Enrollments implements WorkPartyEnrollmentRepository {
  @override
  Future<WorkPartyEnrollment?> getEnrollment(String id) async => id == 'a' * 20
      ? const WorkPartyEnrollment(10, 9)
      : const WorkPartyEnrollment(10, 2);
  @override
  Future<WorkPartyRegistrationPage> listOwnRegistrations(
    String uid, {
    WorkPartyRegistrationCursor? after,
  }) async => WorkPartyRegistrationPage([
    WorkPartyRegistration(_listing('b', 2, WorkPartyArea.bantul), _now),
  ]);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Cursor implements SimulatedDonationHistoryCursor {}

class _Donations implements SimulatedDonationHistoryRepository {
  bool fails = false;

  @override
  Future<SimulatedDonationHistoryPage> list(
    String uid, {
    SimulatedDonationHistoryCursor? after,
  }) async => fails
      ? throw StateError('offline')
      : SimulatedDonationHistoryPage([
          SimulatedDonationHistoryItem(
            listingId: 'c' * 20,
            amountRupiah: 75000,
            createdAt: _now,
          ),
        ], _Cursor());
}

class _Push implements PushService {
  bool allowed = true;
  bool grants = true;
  final log = <String>[];

  @override
  final received = ChangeNotifier();
  @override
  final tapped = ValueNotifier<PushTap?>(null);
  @override
  Future<bool> isAllowed() async => allowed;
  @override
  Future<bool> requestPermission() async => allowed = grants;
  @override
  Future<void> disable(String uid) async {
    allowed = false;
    log.add('disable');
  }

  @override
  Future<void> register(String uid) async => log.add('register');
  @override
  Future<void> unregister(String uid) async {}
  @override
  Future<void> scheduleReminders(
    String uid,
    List<WorkPartyReminder> reminders,
  ) async {}
}

SavedReport _report(String id, String category, String status, int age) =>
    SavedReport(
      id: 'member_$id',
      category: category,
      volume: 'Kecil',
      status: status,
      description: 'Catatan $id',
      location: const ReportLocation(-7.7, 110.3, 5),
      capturedAt: _now.subtract(Duration(days: age)),
      createdAt: _now.subtract(Duration(days: age)),
      photoPath: null,
    );

FakeReportRepository _reports() =>
    FakeReportRepository()
      ..onList = (_, _) async => ReportPage([
        _report('satu', 'Plastik', reportedStatus, 1),
        _report('dua', 'Organik', cleanupCompletedStatus, 2),
        _report('tiga', 'Berbahaya', cleanupRejectedStatus, 3),
      ]);

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pump();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _openApp(WidgetTester tester, {PushService? push}) async {
  final auth = FakeAuthService(_user);
  addTearDown(auth.dispose);
  final reports = _reports();
  final enrollments = _Enrollments();
  final donations = _Donations();
  await tester.pumpWidget(
    MyApp(
      auth: auth,
      reports: fakeReportServices(repository: reports),
      listings: _Listings(),
      enrollments: enrollments,
      fundraisingListings: _Campaigns(),
      donationHistory: donations,
      push: push,
      summary: AccountSummaryLoader(
        reports: reports,
        enrollments: enrollments,
        donations: donations,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _openHome(WidgetTester tester, [_Listings? listings]) async {
  tester.view.physicalSize = const Size(400, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: HomeScreen(
          listings: listings ?? _Listings(),
          enrollments: _Enrollments(),
          campaigns: _Campaigns(),
          onOpenListing: (_) {},
          onOpenCampaign: (_) {},
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Beranda menyapa dan meringkas kontribusi', (tester) async {
    await _openApp(tester);
    expect(find.text('Sinta Dewi'), findsOneWidget);
    expect(find.text('3 laporan', findRichText: true), findsOneWidget);
    expect(find.text('1 aksi', findRichText: true), findsOneWidget);
    // Older donations exist, so the total is marked as partial.
    expect(find.text('Rp75rb+ donasi', findRichText: true), findsOneWidget);

    await tester.tap(find.text('1 aksi', findRichText: true));
    await tester.pumpAndSettle();
    expect(find.text('Kamu ikut'), findsOneWidget);
    expect(find.text('Kabupaten Bantul'), findsOneWidget);
  });

  testWidgets('Cari dan saring aksi terbuka', (tester) async {
    await _openHome(tester);
    expect(find.text('3 aksi terbuka'), findsOneWidget);
    expect(find.text('Terbuka · 9/10 relawan'), findsOneWidget);
    expect(find.text('Tercatat Rp325.000 · 3 hari lagi'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'bantul');
    await tester.pumpAndSettle();
    expect(find.text('1 aksi terbuka'), findsOneWidget);
    expect(find.text('Kabupaten Sleman'), findsNothing);

    await tester.enterText(find.byType(TextField), 'tidak ada');
    await tester.pumpAndSettle();
    expect(find.text('Tidak ada hasil'), findsOneWidget);

    await _tap(tester, find.byTooltip('Hapus pencarian'));
    await _tap(tester, find.text('Galang dana'));
    expect(find.text('1 aksi terbuka'), findsOneWidget);
    expect(find.text('Target Rp500.000'), findsOneWidget);
  });

  testWidgets('Urutan paling butuh bantuan memakai sisa kuota', (tester) async {
    await _openHome(tester);
    double top(String text) => tester.getTopLeft(find.text(text)).dy;
    expect(top('Kabupaten Sleman'), lessThan(top('Kabupaten Bantul')));
    await tester.tap(find.byTooltip('Urutkan'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Paling butuh bantuan'));
    await tester.pumpAndSettle();
    expect(top('Kabupaten Bantul'), lessThan(top('Kabupaten Sleman')));
  });

  testWidgets('Satu daftar gagal tidak menyembunyikan daftar lain', (
    tester,
  ) async {
    await _openHome(tester, _Listings()..fails = true);
    expect(
      find.text('Daftar aksi terbuka tidak dapat dimuat.'),
      findsOneWidget,
    );
    expect(find.text('Target Rp500.000'), findsOneWidget);
  });

  testWidgets('Laporan dapat dicari dan disaring menurut status', (
    tester,
  ) async {
    await _openApp(tester);
    await tester.tap(find.text('Aksi Saya'));
    await tester.pumpAndSettle();
    expect(find.text('3 laporan'), findsOneWidget);
    expect(find.text('Dilaporkan · 1 hari lalu'), findsOneWidget);

    await _tap(tester, find.text('Bukti Ditolak'));
    expect(find.text('1 laporan'), findsOneWidget);
    expect(find.text('Berbahaya'), findsOneWidget);
    expect(find.text('Plastik'), findsNothing);

    await _tap(tester, find.text('Semua'));
    await tester.enterText(find.byType(TextField), 'catatan dua');
    await tester.pumpAndSettle();
    expect(find.text('Organik'), findsOneWidget);
    expect(find.text('Berbahaya'), findsNothing);
  });

  testWidgets('Profil menampilkan total dan mematikan push', (tester) async {
    final push = _Push();
    await _openApp(tester, push: push);
    await tester.tap(find.text('Profil'));
    await tester.pumpAndSettle();
    expect(find.text('SD'), findsOneWidget);
    expect(find.text('Rp75rb+'), findsOneWidget);
    expect(find.text('Aktif'), findsOneWidget);

    push.log.clear();
    await _tap(tester, find.byType(Switch));
    expect(push.log, ['disable']);
    expect(find.text('Nonaktif'), findsOneWidget);

    push.grants = false;
    await _tap(tester, find.byType(Switch));
    expect(push.log, ['disable']);
    expect(find.textContaining('Belum diizinkan'), findsOneWidget);

    push.grants = true;
    await _tap(tester, find.byType(Switch));
    expect(push.log, ['disable', 'register']);
    expect(find.text('Aktif'), findsOneWidget);
  });

  testWidgets('Empat tab muat di layar kecil dengan teks besar', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await _openApp(tester, push: _Push());
    expect(tester.takeException(), isNull);
    for (final tab in ['Aksi Saya', 'Profil', 'Peta']) {
      await tester.tap(find.text(tab).last);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: tab);
    }
    await tester.tap(find.byKey(const ValueKey('navigation-report-button')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: 'Lapor');
  });

  testWidgets('Detail tiap status muat di layar kecil dengan teks besar', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    for (final status in [
      reportedStatus,
      awaitingVerificationStatus,
      cleanupRejectedStatus,
      cleanupCompletedStatus,
    ]) {
      final report = _report(status, 'Puing Bangunan', status, 1);
      final repository = FakeReportRepository()
        ..onGet = ((_, _) async => report)
        ..onPhoto = ((_, _) async => throw StateError('offline'));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ReportDetailScreen(
              key: ValueKey(status),
              uid: 'member',
              reportId: report.id,
              repository: repository,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: status);
      expect(find.bySemanticsLabel(RegExp('^Tahap . dari 4')), findsOneWidget);
    }
  });

  testWidgets('Batal menutup form tanpa menyimpan', (tester) async {
    final report = _report('x', 'Plastik', reportedStatus, 1);
    final repository = FakeReportRepository()
      ..onGet = ((_, _) async => report)
      ..onPhoto = ((_, _) async => throw StateError('offline'));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ReportDetailScreen(
            uid: 'member',
            reportId: report.id,
            repository: repository,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Mulai kerja bakti'));
    expect(find.text('Simpan aksi privat'), findsOneWidget);
    await _tap(tester, find.text('Batal'));
    expect(find.text('Simpan aksi privat'), findsNothing);
    expect(find.text('Mulai kerja bakti'), findsOneWidget);
    expect(repository.actionCalls, isEmpty);
  });

  test('Sumber yang gagal mempertahankan angka sebelumnya', () async {
    final donations = _Donations();
    final loader = AccountSummaryLoader(donations: donations);
    final first = await loader.load('member');
    donations.fails = true;
    final second = await loader.load('member', first);
    expect(second.donatedRupiah, (value: 75000, more: true));
    expect(second.reports, isNull);
  });

  test('Format ringkas', () {
    expect(formatRupiahShort(999), 'Rp999');
    expect(formatRupiahShort(325900), 'Rp325rb');
    expect(formatRupiahShort(1200000), 'Rp1,2jt');
    expect(formatRupiahShort(2000000), 'Rp2jt');
    final now = DateTime(2026, 12, 23, 12);
    String ago(Duration age) => formatRelative(now.subtract(age), now: now);
    expect(ago(const Duration(seconds: 20)), 'Baru saja');
    expect(ago(const Duration(minutes: 59)), '59 menit lalu');
    expect(ago(const Duration(hours: 23)), '23 jam lalu');
    expect(ago(const Duration(days: 6)), '6 hari lalu');
    expect(ago(const Duration(days: 8)), '15 Des 2026');
    expect(formatTimeLeft(now, now: now), 'Berakhir');
    expect(
      formatTimeLeft(now.add(const Duration(hours: 5)), now: now),
      '5 jam lagi',
    );
  });
}
