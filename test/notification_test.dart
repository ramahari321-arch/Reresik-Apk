import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:reresik/main.dart';
import 'package:reresik/src/auth/auth_service.dart';
import 'package:reresik/src/notification/app_notification.dart';
import 'package:reresik/src/notification/push_event_client.dart';
import 'package:reresik/src/notification/push_service.dart';
import 'package:reresik/src/report/report.dart';
import 'package:reresik/src/report/work_party_action.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_auth_service.dart';
import 'support/fake_report_services.dart';

const _member = ReresikUser(uid: 'member', email: 'member@example.test');
final _now = DateTime.utc(2026, 12, 23, 3);
final _bell = find.byIcon(Icons.notifications_outlined);

SavedReport _report(
  String id,
  String status, {
  bool evidence = false,
  DateTime? scheduledAt,
}) => SavedReport(
  id: id,
  category: 'Plastik',
  volume: 'Kecil',
  status: status,
  description: 'Uji',
  location: const ReportLocation(-7, 110, 5),
  capturedAt: _now,
  createdAt: _now,
  photoPath: null,
  action: scheduledAt == null
      ? null
      : WorkPartyAction(
          scheduledAt: scheduledAt,
          timeZone: WorkPartyTimeZone.wib,
          meetingPoint: 'Balai warga',
          volunteerQuota: 5,
        ),
  cleanupEvidence: evidence
      ? CleanupEvidence(
          photoPath: 'x',
          capturedAt: _now,
          submittedAt: _now,
          distanceMeters: 1,
          accuracyMeters: 1,
        )
      : null,
);

class _Decisions implements CleanupDecisionReader {
  bool fail = false;

  @override
  Future<CleanupDecisionReceipt?> readDecision(
    String uid,
    SavedReport report,
  ) async {
    if (fail) throw StateError('offline');
    return (
      attemptId: 'attempt-${report.id}',
      approved: report.status == cleanupCompletedStatus,
      note: 'Foto buram',
      decidedAt: _now.subtract(const Duration(hours: 2)),
    );
  }
}

class _Feed implements NotificationFeed {
  _Feed(this.items);

  List<AppNotification> items;
  int calls = 0;

  @override
  Future<NotificationPage> load(String uid) async {
    calls++;
    return (items: items, reminders: <WorkPartyReminder>[], incomplete: false);
  }
}

class _Signal extends ChangeNotifier {
  void fire() => notifyListeners();
}

class _Push implements PushService {
  bool allowed = false;
  bool grants = true;
  final log = <String>[];

  @override
  final _Signal received = _Signal();

  @override
  final tapped = ValueNotifier<PushTap?>(null);

  @override
  Future<bool> isAllowed() async => allowed;

  @override
  Future<bool> requestPermission() async => allowed = grants;

  @override
  Future<void> disable(String uid) async {
    allowed = false;
    log.add('disable $uid');
  }

  @override
  Future<void> register(String uid) async => log.add('register $uid');

  @override
  Future<void> unregister(String uid) async => log.add('unregister $uid');

  @override
  Future<void> scheduleReminders(
    String uid,
    List<WorkPartyReminder> reminders,
  ) async => log.add('schedule ${reminders.length}');
}

AppNotification _item(String id, NotificationTarget target) => AppNotification(
  id: id,
  icon: Icons.mail_outline,
  title: 'Judul $id',
  body: 'Isi',
  time: _now,
  target: target,
);

Future<FakeAuthService> _open(
  WidgetTester tester,
  _Feed feed, [
  _Push? push,
]) async {
  final auth = FakeAuthService(_member);
  addTearDown(auth.dispose);
  await tester.pumpWidget(
    MyApp(
      auth: auth,
      reports: fakeReportServices(),
      notifications: feed,
      push: push,
    ),
  );
  await tester.pumpAndSettle();
  return auth;
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('Daftar memuat keputusan admin dan jadwal dalam 24 jam', () async {
    final repository = FakeReportRepository()
      ..onList = (_, _) async => ReportPage([
        _report('done', cleanupCompletedStatus, evidence: true),
        _report('redo', cleanupRejectedStatus, evidence: true),
        _report('new', reportedStatus),
        _report(
          'soon',
          actionInProgressStatus,
          scheduledAt: _now.add(const Duration(hours: 5)),
        ),
        _report(
          'later',
          actionInProgressStatus,
          scheduledAt: _now.add(const Duration(days: 3)),
        ),
        _report(
          'past',
          actionInProgressStatus,
          scheduledAt: _now.subtract(const Duration(hours: 1)),
        ),
      ]);
    final decisions = _Decisions();
    final feed = RepositoryNotificationFeed(
      reports: repository,
      decisions: decisions,
      now: () => _now,
    );

    final page = await feed.load('member');
    expect(
      page.items.map((item) => item.id),
      unorderedEquals([
        'review:attempt-done',
        'review:attempt-redo',
        'soon:own:soon',
      ]),
    );
    final rejected = page.items.firstWhere((item) => item.id.endsWith('redo'));
    expect(rejected.title, 'Bukti pembersihan ditolak');
    expect(rejected.body, contains('Foto buram'));
    expect(rejected.target, const NotificationTarget.report('redo'));
    expect(page.reminders!.map((item) => item.id), ['own:soon', 'own:later']);
    expect(page.incomplete, isFalse);

    decisions.fail = true;
    final partial = await feed.load('member');
    expect(partial.incomplete, isTrue);
    expect(partial.items.map((item) => item.id), ['soon:own:soon']);
    expect(partial.reminders, hasLength(2));

    repository.onList = (_, _) async => throw StateError('offline');
    final failed = await feed.load('member');
    expect(failed.incomplete, isTrue);
    expect(failed.reminders, isNull, reason: 'pengingat lama dipertahankan');
  });

  test('Pengingat dijadwalkan sehari dan sejam sebelumnya', () {
    WorkPartyReminder at(Duration lead) => WorkPartyReminder(
      'a',
      _now.add(lead),
      'Balai',
      const NotificationTarget.joined(),
    );
    final alarms = reminderAlarms([
      at(const Duration(days: 2)),
      at(const Duration(hours: 5)),
      at(const Duration(minutes: 30)),
    ], _now);
    expect(alarms.map((alarm) => alarm.at.difference(_now)), const [
      Duration(days: 1),
      Duration(hours: 47),
      Duration(hours: 4),
    ]);
  });

  test('Tujuan notifikasi bertahan lewat payload', () {
    for (final target in const [
      NotificationTarget.report('member_1'),
      NotificationTarget.invitations(),
      NotificationTarget.joined(),
    ]) {
      expect(NotificationTarget.decode(target.encode()), target);
    }
    for (final unknown in [null, '', 'report:', 'lain', 3]) {
      expect(NotificationTarget.decode(unknown), isNull);
    }
  });

  testWidgets('Lonceng menandai yang baru sampai halamannya ditutup', (
    tester,
  ) async {
    final feed = _Feed([
      _item('a', const NotificationTarget.report('member_1')),
    ]);
    await _open(tester, feed);
    expect(find.byTooltip('Notifikasi, 1 baru'), findsOneWidget);

    await tester.tap(_bell);
    await tester.pumpAndSettle();
    expect(find.text('Notifikasi'), findsOneWidget);
    expect(find.text('Judul a'), findsOneWidget);
    expect(
      find.bySemanticsLabel(RegExp('Judul a, belum dibaca')),
      findsOneWidget,
    );
    expect(_bell, findsNothing);

    await tester.tap(find.byTooltip('Tutup notifikasi'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Notifikasi'), findsOneWidget);

    // Still read after a restart.
    await tester.pumpWidget(const SizedBox());
    await _open(tester, feed);
    expect(find.byTooltip('Notifikasi'), findsOneWidget);
  });

  testWidgets('Notifikasi membuka laporan dan undangan', (tester) async {
    final feed = _Feed([
      _item('a', const NotificationTarget.report('member_1')),
    ]);
    await _open(tester, feed);
    await tester.tap(_bell);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Judul a'));
    await tester.pumpAndSettle();
    expect(find.text('Detail laporan'), findsOneWidget);
    expect(_bell, findsNothing);
  });

  testWidgets('Kosong menampilkan penjelasan; kembali menutup halaman', (
    tester,
  ) async {
    await _open(tester, _Feed([]));
    await tester.tap(_bell);
    await tester.pumpAndSettle();
    expect(find.text('Belum ada notifikasi'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(_bell, findsOneWidget);
  });

  testWidgets('Izin HP ditawarkan, lalu perangkat didaftarkan', (tester) async {
    final push = _Push()..grants = false;
    await _open(tester, _Feed([]), push);
    await tester.tap(_bell);
    await tester.pumpAndSettle();
    push.log.clear();
    await tester.tap(find.text('Aktifkan'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Belum diizinkan'), findsOneWidget);
    expect(push.log, isEmpty);

    push.grants = true;
    await tester.tap(find.text('Aktifkan'));
    await tester.pumpAndSettle();
    expect(push.log, ['register member']);
    expect(find.text('Aktifkan'), findsNothing);
  });

  testWidgets('Push memuat ulang; ketukan hanya untuk akun yang masuk', (
    tester,
  ) async {
    final push = _Push()..allowed = true;
    final feed = _Feed([]);
    // The tap that launched the app arrives before the shell exists.
    push.tapped.value = (
      uid: 'member',
      target: const NotificationTarget.report('member_1'),
    );
    final auth = await _open(tester, feed, push);
    expect(find.text('Detail laporan'), findsOneWidget);
    expect(push.tapped.value, isNull);
    expect(push.log, contains('register member'));
    expect(push.log, contains('schedule 0'));

    await tester.tap(find.text('Beranda'));
    await tester.pumpAndSettle();
    final calls = feed.calls;
    push.received.fire();
    await tester.pumpAndSettle();
    expect(feed.calls, calls + 1);
    push.tapped.value = (
      uid: 'other',
      target: const NotificationTarget.report('other_1'),
    );
    await tester.pumpAndSettle();
    expect(find.text('Detail laporan'), findsNothing);
    expect(push.tapped.value, isNull);

    await tester.tap(find.text('Profil').last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Keluar'));
    await tester.pump();
    await tester.tap(find.text('Keluar'));
    await tester.pumpAndSettle();
    expect(push.log.last, 'unregister member');
    expect(await auth.users.first, isNull);
  });

  test(
    'Kabar ke gateway memakai token pengguna dan tidak pernah melempar',
    () async {
      final requests = <http.Request>[];
      var status = 204;
      PushEventClient client({String? token = 'abc'}) => PushEventClient(
        Uri.parse('https://example.test/functions/v1/photo'),
        (uid) async => token,
        client: () => MockClient((request) async {
          requests.add(request);
          if (status == 0) throw http.ClientException('offline');
          return http.Response('', status);
        }),
      );
      await client().reviewed('boss', 'member_1', 'attempt');
      expect(
        requests.single.url.toString(),
        'https://example.test/functions/v1/photo/v1/notify',
      );
      expect(requests.single.headers['Authorization'], 'Bearer abc');
      expect(jsonDecode(requests.single.body), {
        'type': 'review',
        'reportId': 'member_1',
        'attemptId': 'attempt',
      });
      for (final failure in [403, 0]) {
        status = failure;
        await client().invited('member', 'guest', 'listing');
      }
      await client(token: null).invited('member', 'guest', 'listing');
      expect(requests, hasLength(3));
    },
  );
}
