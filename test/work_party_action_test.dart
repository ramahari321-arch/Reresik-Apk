import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:reresik/main.dart';
import 'package:reresik/src/auth/auth_service.dart';
import 'package:reresik/src/report/report.dart';
import 'package:reresik/src/report/report_work_party_section.dart';
import 'package:reresik/src/report/work_party_action.dart';
import 'package:reresik/src/ui/components.dart';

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
const _date = 'Tanggal';
const _time = 'Jam';
const _meetingPoint = 'Titik temu';
const _quota = 'Kuota relawan (1–100)';

SavedReport _report({
  WorkPartyAction? action,
  CleanupEvidence? evidence,
  ({String note, DateTime decidedAt})? rejection,
}) => SavedReport(
  id: 'member_report',
  category: 'Plastik',
  volume: 'Kecil',
  status: rejection != null
      ? cleanupRejectedStatus
      : evidence != null
      ? awaitingVerificationStatus
      : action == null
      ? reportedStatus
      : actionInProgressStatus,
  description: 'Botol plastik',
  location: const ReportLocation(-7.12, 112.12, 12.5),
  capturedAt: DateTime.utc(2026, 12, 15),
  createdAt: DateTime.utc(2026, 12, 16),
  photoPath: 'reports/member/member_report/before.jpg',
  action: action,
  cleanupEvidence: evidence,
  cleanupRejection: rejection,
);

Future<FakeAuthService> _openApp(
  WidgetTester tester,
  FakeReportRepository repository, {
  FakeReportCamera? camera,
  FakeReportLocator? locator,
}) async {
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  final auth = FakeAuthService(_user);
  addTearDown(auth.dispose);
  await tester.pumpWidget(
    MyApp(
      auth: auth,
      reports: fakeReportServices(
        repository: repository,
        camera: camera,
        locator: locator,
      ),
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
  if (tester.widget<TextField>(field).readOnly) {
    // Filled by a picker, which has its own tests.
    tester.widget<TextField>(field).controller!.text = value;
  } else {
    await tester.enterText(field, value);
  }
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

/// `DD-MM-YYYY, HH:mm` in WITA, the format the form expects.
String _futureScheduleText() {
  final time = DateTime.now().toUtc().add(const Duration(days: 2, hours: 8));
  String two(int value) => value.toString().padLeft(2, '0');
  return '${two(time.day)}-${two(time.month)}-${time.year}, '
      '${two(time.hour)}:${two(time.minute)}';
}

Future<void> _fillFuture(WidgetTester tester) async {
  final schedule = _futureScheduleText();
  await _fill(
    tester,
    date: schedule.substring(0, 10),
    time: schedule.substring(12, 17),
  );
}

void main() {
  testWidgets('Owner refresh reveals rejection and retains replacement draft', (
    tester,
  ) async {
    final now = DateTime.now();
    final action = WorkPartyAction(
      scheduledAt: now.subtract(const Duration(hours: 1)),
      timeZone: WorkPartyTimeZone.wib,
      meetingPoint: 'Balai warga',
      volunteerQuota: 10,
    );
    final evidence = CleanupEvidence(
      photoPath: 'after.jpg',
      capturedAt: now,
      submittedAt: now,
      distanceMeters: 1,
      accuracyMeters: 5,
    );
    var report = _report(action: action, evidence: evidence);
    final repository = FakeReportRepository()
      ..onPhoto = ((_, _) async => Uint8List(0))
      ..onGet = ((_, _) async => report)
      ..onList = ((_, _) async => ReportPage([report]));
    final camera = FakeReportCamera();
    await _openApp(tester, repository, camera: camera);
    await _tap(tester, find.text('Aksi Saya'));
    await _tap(tester, find.text('Plastik'));
    report = _report(
      action: action,
      evidence: evidence,
      rejection: (note: 'Sampah masih terlihat.', decidedAt: now),
    );
    await _tap(tester, find.text('Segarkan detail laporan'));
    expect(
      find.text('Catatan penolakan: Sampah masih terlihat.'),
      findsOneWidget,
    );
    await _tap(tester, find.text('Ambil bukti pembersihan'));
    final captured = await camera.session!.takePhoto();
    camera.session!.onCapture = () async => ReportPhoto(captured.jpeg, now);
    await _tap(tester, find.text('Ambil foto sesudah'));
    expect(find.text('Kirim bukti pembersihan'), findsOneWidget);
    await _tap(tester, find.text('Segarkan detail laporan'));
    expect(find.text('Kirim bukti pembersihan'), findsOneWidget);
  });
  for (final deferCamera in [false, true]) {
    testWidgets(
      'Evidence keeps no preview when ${deferCamera ? 'camera' : 'preflight'} completes inactive',
      (tester) async {
        final report = _report(
          action: WorkPartyAction(
            scheduledAt: DateTime.now().subtract(const Duration(minutes: 1)),
            timeZone: WorkPartyTimeZone.wib,
            meetingPoint: 'Balai warga',
            volunteerQuota: 4,
          ),
        );
        final repository = FakeReportRepository()
          ..onList = ((_, _) async => ReportPage([report]))
          ..onGet = ((_, _) async => report)
          ..onPhoto = ((_, _) async => throw const ReportFailure('offline'));
        final camera = FakeReportCamera();
        final locator = FakeReportLocator();
        final preflight = Completer<void>();
        final cameraOpen = Completer<ReportCameraSession>();
        final lateSession = FakeReportCameraSession();
        var openCalls = 0;
        locator.onPrepareEvidenceLocation = () => preflight.future;
        camera.onOpen = () async {
          openCalls++;
          return deferCamera ? cameraOpen.future : lateSession;
        };
        await _openApp(tester, repository, camera: camera, locator: locator);
        await _tap(tester, find.text('Aksi Saya'));
        await _tap(tester, find.text('Plastik'));
        final open = find.text('Ambil bukti pembersihan');
        await tester.ensureVisible(open);
        await tester.tap(open);
        await tester.pump();
        if (deferCamera) {
          preflight.complete();
          await tester.pump();
          expect(openCalls, 1);
        }

        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        if (deferCamera) {
          cameraOpen.complete(lateSession);
        } else {
          preflight.complete();
        }
        // Frames may stop while inactive; let completion callbacks run first.
        await tester.pump();
        final callsWhileInactive = openCalls;
        final closedWhileInactive = lateSession.closed;
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pumpAndSettle();

        expect(callsWhileInactive, deferCamera ? 1 : 0);
        if (deferCamera) expect(closedWhileInactive, isTrue);
        expect(find.text('Ambil foto sesudah'), findsNothing);
        camera.onOpen = null;
        await _tap(tester, open);
        expect(find.text('Ambil foto sesudah'), findsOneWidget);
      },
    );
  }

  testWidgets('Only a due work party offers proof from report detail', (
    tester,
  ) async {
    final repository = FakeReportRepository();
    final now = DateTime.now().toUtc();
    var report = _report(
      action: WorkPartyAction(
        scheduledAt: now.subtract(const Duration(minutes: 1)),
        timeZone: WorkPartyTimeZone.wib,
        meetingPoint: 'Balai warga',
        volunteerQuota: 4,
      ),
    );
    repository.onList = (_, _) async => ReportPage([report]);
    repository.onGet = (_, _) async => report;
    repository.onPhoto = (_, _) async => throw const ReportFailure('offline');
    final camera = FakeReportCamera();
    final locator = FakeReportLocator()
      ..fixTime = () => now.add(const Duration(seconds: 21));
    var gpsRequests = 0;
    final permission = Completer<void>();
    locator.onPrepareEvidenceLocation = () => permission.future;
    locator.onLocate = () async {
      gpsRequests++;
      return const ReportLocation(-7.121, 112.12, 13.5);
    };
    final attempts = <CleanupEvidenceDraft>[];
    repository.onSubmitCleanupEvidence = (uid, id, draft) async {
      attempts.add(draft);
      if (attempts.length <= 2) throw StateError('Response lost');
      if (attempts.length == 3) {
        throw const CleanupEvidenceRejection('Server confirmed no receipt.');
      }
      report = _report(
        action: report.action,
        evidence: CleanupEvidence(
          photoPath: cleanupEvidencePhotoPath(uid, id, draft.attemptId),
          capturedAt: draft.photo.capturedAt,
          submittedAt: now,
          distanceMeters: draft.distanceMeters,
          accuracyMeters: draft.accuracyMeters,
        ),
      );
      return (report: report, conflict: false);
    };
    await _openApp(tester, repository, camera: camera, locator: locator);
    await _tap(tester, find.text('Aksi Saya'));
    await _tap(tester, find.text('Plastik'));
    expect(find.text('Ambil bukti pembersihan'), findsOneWidget);
    final open = find.text('Ambil bukti pembersihan');
    await tester.ensureVisible(open);
    await tester.tap(open);
    await tester.pump();
    expect(camera.session, isNull);
    expect(find.text('Ambil foto sesudah'), findsNothing);
    expect(gpsRequests, 0);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    permission.complete();
    await tester.pumpAndSettle();
    expect(find.text('Ambil foto sesudah'), findsOneWidget);
    final bytes = (await FakeReportCameraSession().takePhoto()).jpeg;
    final pendingPhoto = Completer<ReportPhoto>();
    camera.session!.onCapture = () => pendingPhoto.future;
    final shutter = find.text('Ambil foto sesudah');
    await tester.ensureVisible(shutter);
    await tester.tap(shutter);
    await tester.pump();
    expect(gpsRequests, 1);
    pendingPhoto.complete(ReportPhoto(bytes, now));
    await tester.pumpAndSettle();
    expect(find.textContaining('maksimal 20 detik'), findsOneWidget);
    expect(find.text('Kirim bukti pembersihan'), findsNothing);

    locator.fixTime = () => now.subtract(const Duration(seconds: 20));
    await _tap(tester, find.text('Ambil bukti pembersihan'));
    camera.session!.onCapture = () async => ReportPhoto(bytes, now);
    await _tap(tester, find.text('Ambil foto sesudah'));
    expect(
      find.text('Lokasi di luar batas (>50 m). Bukti tetap dapat dikirim.'),
      findsOneWidget,
    );
    expect(find.text('Akurasi GPS bukti\n±13.5 m'), findsOneWidget);
    await _tap(tester, find.text('Kirim bukti pembersihan'));
    expect(find.widgetWithText(StatusChip, 'Aksi Berjalan'), findsOneWidget);
    expect(find.text('Ambil ulang bukti'), findsNothing);

    await _tap(tester, find.byTooltip('Kembali ke daftar laporan'));
    await _tap(tester, find.text('Plastik'));
    await _tap(tester, find.text('Coba kirim ulang bukti'));
    expect(attempts.last, same(attempts.first));
    expect(find.text('Ambil ulang bukti'), findsNothing);
    await _tap(tester, find.text('Coba kirim ulang bukti'));
    expect(attempts.last, same(attempts.first));
    expect(find.text('Ambil ulang bukti'), findsOneWidget);
    await _tap(tester, find.text('Ambil ulang bukti'));
    await _tap(tester, find.text('Ambil bukti pembersihan'));
    camera.session!.onCapture = () async => ReportPhoto(bytes, now);
    await _tap(tester, find.text('Ambil foto sesudah'));
    await _tap(tester, find.text('Kirim bukti pembersihan'));
    expect(attempts.last.attemptId, isNot(attempts.first.attemptId));
    expect(attempts.last.distanceMeters, closeTo(111.3, .2));
    expect(
      find.widgetWithText(StatusChip, 'Menunggu Verifikasi'),
      findsOneWidget,
    );
    expect(find.text('Bukti pembersihan dikirim.'), findsOneWidget);
  });

  testWidgets('Inactive while pairing discards late photo and GPS', (
    tester,
  ) async {
    final now = DateTime.now();
    final report = _report(
      action: WorkPartyAction(
        scheduledAt: now.subtract(const Duration(minutes: 1)),
        timeZone: WorkPartyTimeZone.wib,
        meetingPoint: 'Balai warga',
        volunteerQuota: 4,
      ),
    );
    final repository = FakeReportRepository()
      ..onList = ((_, _) async => ReportPage([report]))
      ..onGet = ((_, _) async => report)
      ..onPhoto = ((_, _) async => throw const ReportFailure('offline'));
    final camera = FakeReportCamera();
    final locator = FakeReportLocator()..fixTime = () => now;
    final pendingFix = Completer<ReportLocation>();
    locator.onLocate = () => pendingFix.future;
    await _openApp(tester, repository, camera: camera, locator: locator);
    await _tap(tester, find.text('Aksi Saya'));
    await _tap(tester, find.text('Plastik'));
    await _tap(tester, find.text('Ambil bukti pembersihan'));
    final session = camera.session!;
    final pendingPhoto = Completer<ReportPhoto>();
    session.onCapture = () => pendingPhoto.future;
    final shutter = find.text('Ambil foto sesudah');
    await tester.ensureVisible(shutter);
    await tester.tap(shutter);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    final closedOnInactive = session.closed;
    final bytes = (await FakeReportCameraSession().takePhoto()).jpeg;
    pendingPhoto.complete(ReportPhoto(bytes, now));
    pendingFix.complete(report.location);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(closedOnInactive, isTrue);
    expect(find.text('Kirim bukti pembersihan'), findsNothing);
    expect(repository.idCalls, 0);
  });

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
          '29 Feb 2028, 00:15 ${zone.label}',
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

      expect(find.text('Pilih tanggal.'), findsOneWidget);
      expect(find.text('Pilih jam.'), findsOneWidget);
      // Filled in from the phone where that zone is Indonesian.
      expect(
        find.text('Pilih zona waktu.'),
        WorkPartyTimeZone.current == null ? findsOneWidget : findsNothing,
      );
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
      expect(find.widgetWithText(StatusChip, 'Dilaporkan'), findsOneWidget);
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
      expect(find.widgetWithText(StatusChip, 'Dilaporkan'), findsOneWidget);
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
      expect(find.widgetWithText(StatusChip, 'Aksi Berjalan'), findsOneWidget);
      expect(find.text('Ambil bukti pembersihan'), findsNothing);
      expect(find.text('Titik temu\nBalai warga'), findsOneWidget);
      expect(find.text('Kuota relawan\n100'), findsOneWidget);
      expect(find.text('Foto laporan tidak dapat dimuat.'), findsOneWidget);
      expect(find.text(_start), findsNothing);
      final schedule = request.action.timeZone.formatSchedule(
        request.action.scheduledAt,
      );
      expect(find.text('Jadwal\n$schedule'), findsOneWidget);

      await _tap(tester, find.byTooltip('Kembali ke peta'));
      expect(repository.listCalls, hasLength(1));
      await _tap(tester, find.byTooltip('Segarkan'));
      await _tap(tester, find.bySemanticsLabel('Plastik · Aksi Berjalan'));
      expect(find.text('Jadwal\n$schedule'), findsOneWidget);
      expect(find.text(_success), findsNothing);
      expect(repository.detailCalls, hasLength(2));

      await _tap(tester, find.text('Aksi Saya'));
      expect(find.textContaining('Aksi Berjalan ·'), findsOneWidget);
      await _tap(tester, find.text('Plastik'));
      expect(find.text('Jadwal\n$schedule'), findsOneWidget);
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
      expect(find.text('Jadwal\n2 Jan 2027, 08:01 WITA'), findsOneWidget);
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
    expect(find.widgetWithText(StatusChip, 'Aksi Berjalan'), findsOneWidget);
    expect(find.text('Jadwal\n3 Mei 2027, 05:00 WIT'), findsOneWidget);
    expect(find.text('Titik temu\nLapangan'), findsOneWidget);
    expect(find.text('Kuota relawan\n9'), findsOneWidget);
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
    expect(find.widgetWithText(StatusChip, 'Dilaporkan'), findsOneWidget);
    expect(repository.detailCalls, hasLength(2));
  });
}
