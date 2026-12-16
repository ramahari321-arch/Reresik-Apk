import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:reresik/main.dart';
import 'package:reresik/src/auth/auth_service.dart';
import 'package:reresik/src/report/report.dart';
import 'package:reresik/src/report/report_work_party_section.dart';
import 'package:reresik/src/report/work_party_action.dart';

import 'support/fake_auth_service.dart';
import 'support/fake_report_services.dart';

const _user = ReresikUser(uid: 'member', email: 'member@example.test');
const _start = 'Mulai kerja bakti';
const _save = 'Simpan aksi privat';
const _retry = 'Coba simpan ulang';
const _check = 'Periksa laporan di server';
const _success = 'Aksi privat tersimpan.';
const _conflict =
    'Laporan ini sudah memiliki aksi berbeda. Aksi tersimpan ditampilkan.';
const _date = 'Tanggal (DD-MM-YYYY)';
const _time = 'Waktu (HH:mm)';
const _meetingPoint = 'Titik temu';
const _quota = 'Kuota relawan (1–100)';

SavedReport _report({WorkPartyAction? action}) => SavedReport(
  id: 'member_report',
  category: 'Plastik',
  volume: 'Kecil',
  status: action == null ? reportedStatus : actionInProgressStatus,
  description: 'Botol plastik',
  location: const ReportLocation(-7.12, 112.12, 12.5),
  capturedAt: DateTime.utc(2026, 12, 15),
  createdAt: DateTime.utc(2026, 12, 16),
  photoPath: 'reports/member/member_report/before.jpg',
  action: action,
);

Future<FakeAuthService> _openApp(
  WidgetTester tester,
  FakeReportRepository repository,
) async {
  final auth = FakeAuthService(_user);
  addTearDown(auth.dispose);
  await tester.pumpWidget(
    MyApp(
      auth: auth,
      reports: fakeReportServices(repository: repository),
    ),
  );
  await tester.pumpAndSettle();
  return auth;
}

Finder _field(String label) => find.byWidgetPredicate(
  (widget) => widget is TextField && widget.decoration?.labelText == label,
);

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _enter(WidgetTester tester, String label, String value) async {
  final field = _field(label);
  await tester.ensureVisible(field);
  await tester.enterText(field, value);
  await tester.pumpAndSettle();
}

Future<void> _fill(
  WidgetTester tester, {
  required String date,
  required String time,
  String zone = 'WITA',
}) async {
  await _enter(tester, _date, date);
  await _enter(tester, _time, time);
  await _tap(tester, find.text('Zona waktu'));
  await _tap(tester, find.text(zone).last);
  await _enter(tester, _meetingPoint, '  Balai warga  ');
  await _enter(tester, _quota, '100');
}

String _futureScheduleText() => WorkPartyTimeZone.wita.formatSchedule(
  DateTime.now().add(const Duration(days: 2)),
);

Future<void> _fillFuture(WidgetTester tester) async {
  final schedule = _futureScheduleText();
  await _fill(
    tester,
    date: schedule.substring(0, 10),
    time: schedule.substring(12, 17),
  );
}

void main() {
  test(
    'Selected zones convert from wall time and format across UTC midnight',
    () {
      for (final (zone, hour) in [
        (WorkPartyTimeZone.wib, 17),
        (WorkPartyTimeZone.wita, 16),
        (WorkPartyTimeZone.wit, 15),
      ]) {
        final timestamp = zone.parseSchedule('29-02-2028', '00:15');
        expect(timestamp, DateTime.utc(2028, 2, 28, hour, 15));
        expect(timestamp!.isUtc, isTrue);
        expect(
          zone.formatSchedule(timestamp.toLocal()),
          '29-02-2028, 00:15 ${zone.label}',
        );
      }

      for (final date in [
        '29-02-2027',
        '31-04-2028',
        '00-03-2028',
        '01-13-2028',
        '01-01-0000',
        '1-02-2028',
        '2028-02-01',
        '01-02-2028\n',
      ]) {
        expect(WorkPartyTimeZone.wib.parseSchedule(date, '10:00'), isNull);
      }
      for (final time in ['24:00', '23:60', '1:00', '01:00:00', ' 01:00']) {
        expect(WorkPartyTimeZone.wib.parseSchedule('01-02-2028', time), isNull);
      }
    },
  );

  test('Schedule, UTF-8 meeting point, and integer quota bounds', () {
    final now = DateTime.utc(2027, 1, 2);
    final last = now.add(const Duration(days: 365));
    expect(isValidWorkPartySchedule(now, now), isFalse);
    expect(
      isValidWorkPartySchedule(now.add(const Duration(seconds: 1)), now),
      isTrue,
    );
    expect(isValidWorkPartySchedule(last, now), isTrue);
    expect(
      isValidWorkPartySchedule(last.add(const Duration(seconds: 1)), now),
      isFalse,
    );
    expect(isValidWorkPartyMeetingPoint(''), isFalse);
    expect(isValidWorkPartyMeetingPoint('é' * 160), isTrue);
    expect(isValidWorkPartyMeetingPoint('é' * 161), isFalse);
    expect(isValidWorkPartyMeetingPoint('😀' * 80), isTrue);
    expect(isValidWorkPartyMeetingPoint('😀' * 81), isFalse);
    expect(parseWorkPartyQuota('1'), 1);
    expect(parseWorkPartyQuota('100'), 100);
    for (final value in ['0', '101', '1.0', '1e1', '-2', ' 1', '1\n', '']) {
      expect(parseWorkPartyQuota(value), isNull);
    }
  });

  testWidgets(
    'Inline form requires valid fields and permits correction after a definite refusal',
    (tester) async {
      final repository = FakeReportRepository()
        ..onList = ((_, _) async => ReportPage([_report()]))
        ..onGet = ((_, _) async => _report())
        ..onPhoto = ((_, _) async => throw StateError('missing photo'))
        ..onStartWorkParty = (_, _, _) async =>
            throw const WorkPartyRejection('Jadwal ditolak server.');
      await _openApp(tester, repository);
      await _tap(tester, find.text('Aksi Saya'));
      await _tap(tester, find.text('Plastik'));
      await _tap(tester, find.text(_start));
      await _enter(tester, _date, '31-02-2028');
      await _enter(tester, _time, '24:00');
      await _enter(tester, _meetingPoint, '   ');
      await _enter(tester, _quota, '2.5');
      await _tap(tester, find.text(_save));

      expect(
        find.text('Masukkan tanggal yang valid (DD-MM-YYYY).'),
        findsOneWidget,
      );
      expect(find.text('Masukkan waktu yang valid (HH:mm).'), findsOneWidget);
      expect(find.text('Pilih zona waktu.'), findsOneWidget);
      expect(find.text('Isi titik temu (1–160 karakter).'), findsOneWidget);
      expect(
        find.text('Isi kuota dengan bilangan bulat 1–100.'),
        findsOneWidget,
      );
      expect(repository.actionCalls, isEmpty);

      await _fill(tester, date: '01-01-2000', time: '00:00');
      await _tap(tester, find.text(_save));
      expect(
        find.text('Jadwal harus setelah sekarang dan paling jauh 365 hari.'),
        findsOneWidget,
      );
      expect(repository.actionCalls, isEmpty);

      final schedule = _futureScheduleText();
      await _enter(tester, _date, schedule.substring(0, 10));
      await _enter(tester, _time, schedule.substring(12, 17));
      await _tap(tester, find.text(_save));
      expect(find.text('Jadwal ditolak server.'), findsOneWidget);
      expect(find.text(_success), findsNothing);
      expect(find.text('Status: Dilaporkan'), findsOneWidget);
      expect(tester.widget<TextField>(_field(_meetingPoint)).enabled, isTrue);
      expect(repository.actionCalls, hasLength(1));
    },
  );

  testWidgets(
    'Double save waits for ack; refreshed map and reopened detail show saved action',
    (tester) async {
      var current = _report();
      final pending = Completer<WorkPartyResult>();
      final repository = FakeReportRepository()
        ..onList = ((_, _) async => ReportPage([current]))
        ..onGet = ((_, _) async => current)
        ..onPhoto = ((_, _) async => throw StateError('missing photo'))
        ..onStartWorkParty = (_, _, _) => pending.future;
      await _openApp(tester, repository);
      await _tap(tester, find.text('Peta'));
      await _tap(tester, find.bySemanticsLabel('Plastik · Dilaporkan'));
      await _tap(tester, find.text(_start));
      await _fillFuture(tester);
      final save = find.text(_save);
      await tester.ensureVisible(save);
      await tester.tap(save);
      await tester.tap(save);
      await tester.pump();
      expect(find.text(_success), findsNothing);
      expect(find.text('Status: Dilaporkan'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, _save))
            .onPressed,
        isNull,
      );
      final request = repository.actionCalls.single;
      expect(request.uid, _user.uid);
      expect(request.id, current.id);
      expect(request.action.meetingPoint, 'Balai warga');
      expect(request.action.volunteerQuota, 100);
      expect(request.action.timeZone, WorkPartyTimeZone.wita);
      expect(request.action.scheduledAt.isUtc, isTrue);

      current = _report(action: request.action);
      pending.complete((report: current, conflict: false));
      await tester.pumpAndSettle();
      expect(find.text(_success), findsOneWidget);
      expect(find.text('Status: Aksi Berjalan'), findsOneWidget);
      expect(find.text('Titik temu: Balai warga'), findsOneWidget);
      expect(find.text('Kuota relawan: 100'), findsOneWidget);
      expect(find.text('Foto laporan tidak dapat dimuat.'), findsOneWidget);
      expect(find.text(_start), findsNothing);
      final schedule = request.action.timeZone.formatSchedule(
        request.action.scheduledAt,
      );
      expect(find.text('Jadwal: $schedule'), findsOneWidget);

      await _tap(tester, find.byTooltip('Kembali ke peta'));
      expect(repository.listCalls, hasLength(1));
      await _tap(tester, find.text('Segarkan'));
      await _tap(tester, find.bySemanticsLabel('Plastik · Aksi Berjalan'));
      expect(find.text('Jadwal: $schedule'), findsOneWidget);
      expect(find.text(_success), findsNothing);
      expect(repository.detailCalls, hasLength(2));

      await _tap(tester, find.text('Aksi Saya'));
      expect(find.textContaining('Aksi Berjalan ·'), findsOneWidget);
      await _tap(tester, find.text('Plastik'));
      expect(find.text('Jadwal: $schedule'), findsOneWidget);
      expect(find.text(_start), findsNothing);
      expect(repository.actionCalls, hasLength(1));
    },
  );

  testWidgets(
    'Uncertain payload stays locked after denial; expired retry and server reconcile',
    (tester) async {
      var clock = DateTime.utc(2027, 1, 2);
      var report = _report();
      final repository = FakeReportRepository()
        ..onStartWorkParty = (_, _, _) async => throw StateError('ack lost');
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (_, update) => SingleChildScrollView(
                child: ReportWorkPartySection(
                  report: report,
                  uid: _user.uid,
                  repository: repository,
                  onReport: (updated) => update(() => report = updated),
                  now: () => clock,
                ),
              ),
            ),
          ),
        ),
      );
      await _tap(tester, find.text(_start));
      await _fill(tester, date: '02-01-2027', time: '08:01');
      await _tap(tester, find.text(_save));
      final original = repository.actionCalls.single.action;
      expect(original.scheduledAt, DateTime.utc(2027, 1, 2, 0, 1));
      expect(tester.widget<TextField>(_field(_meetingPoint)).enabled, isFalse);
      expect(find.text(_success), findsNothing);

      clock = original.scheduledAt.add(const Duration(days: 1));
      repository.onStartWorkParty = (_, _, _) async =>
          throw const WorkPartyRejection('Izin ditolak.');
      await _tap(tester, find.text(_retry));
      expect(repository.actionCalls, hasLength(2));
      expect(repository.actionCalls.last.action, same(original));
      expect(tester.widget<TextField>(_field(_meetingPoint)).enabled, isFalse);
      expect(find.text(_save), findsNothing);
      expect(find.text(_success), findsNothing);

      await _tap(tester, find.text(_check));
      expect(
        find.text('Belum ada aksi yang dikonfirmasi server.'),
        findsOneWidget,
      );
      expect(tester.widget<TextField>(_field(_meetingPoint)).enabled, isFalse);
      repository.onCheckWorkParty = (_, _, action) async =>
          (report: _report(action: action), conflict: false);
      await _tap(tester, find.text(_check));
      expect(repository.actionChecks.last.action, same(original));
      expect(find.text(_success), findsOneWidget);
      expect(find.text('Jadwal: 02-01-2027, 08:01 WITA'), findsOneWidget);
    },
  );

  testWidgets('Competing action shows server fields without claiming save', (
    tester,
  ) async {
    final winner = _report(
      action: WorkPartyAction(
        scheduledAt: DateTime.utc(2027, 5, 2, 20),
        timeZone: WorkPartyTimeZone.wit,
        meetingPoint: 'Lapangan',
        volunteerQuota: 9,
      ),
    );
    final repository = FakeReportRepository()
      ..onList = ((_, _) async => ReportPage([_report()]))
      ..onGet = ((_, _) async => _report())
      ..onPhoto = ((_, _) async => throw StateError('missing photo'))
      ..onStartWorkParty = (_, _, _) async => (report: winner, conflict: true);
    await _openApp(tester, repository);
    await _tap(tester, find.text('Aksi Saya'));
    await _tap(tester, find.text('Plastik'));
    await _tap(tester, find.text(_start));
    await _fillFuture(tester);
    await _tap(tester, find.text(_save));

    expect(find.text(_conflict), findsOneWidget);
    expect(find.text('Status: Aksi Berjalan'), findsOneWidget);
    expect(find.text('Jadwal: 03-05-2027, 05:00 WIT'), findsOneWidget);
    expect(find.text('Titik temu: Lapangan'), findsOneWidget);
    expect(find.text('Kuota relawan: 9'), findsOneWidget);
    expect(find.text(_success), findsNothing);
    expect(find.text(_retry), findsNothing);
    expect(find.text(_start), findsNothing);
    expect(repository.actionCalls, hasLength(1));
  });

  testWidgets('Sign-out drops inline form and ignores late save result', (
    tester,
  ) async {
    final pending = Completer<WorkPartyResult>();
    final repository = FakeReportRepository()
      ..onList = ((uid, _) async =>
          ReportPage(uid == _user.uid ? [_report()] : []))
      ..onGet = ((_, _) async => _report())
      ..onPhoto = ((_, _) async => throw StateError('missing photo'))
      ..onStartWorkParty = (_, _, _) => pending.future;
    final auth = await _openApp(tester, repository);
    await _tap(tester, find.text('Aksi Saya'));
    await _tap(tester, find.text('Plastik'));
    await _tap(tester, find.text(_start));
    await _fillFuture(tester);
    final save = find.text(_save);
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pump();
    expect(repository.actionCalls, hasLength(1));

    auth.setUser(null);
    await tester.pumpAndSettle();
    expect(find.text(_save), findsNothing);
    auth.setUser(_user);
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Aksi Saya'));
    await _tap(tester, find.text('Plastik'));
    pending.complete((
      report: _report(action: repository.actionCalls.single.action),
      conflict: false,
    ));
    await tester.pumpAndSettle();
    expect(find.text(_start), findsOneWidget);
    expect(find.text(_success), findsNothing);
    expect(find.text('Status: Dilaporkan'), findsOneWidget);
    expect(repository.detailCalls, hasLength(2));
  });
}
