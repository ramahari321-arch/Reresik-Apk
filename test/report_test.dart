import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show GestureSettings;

import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:reresik/main.dart';
import 'package:reresik/src/auth/auth_service.dart';
import 'package:reresik/src/report/report.dart';
import 'package:reresik/src/report/work_party_action.dart';
import 'package:reresik/src/ui/components.dart';

import 'support/fake_auth_service.dart';
import 'support/fake_report_services.dart';

final _bar = find.byKey(const ValueKey('reresik-navigation-bar'));
final _miniMap = find.byKey(const ValueKey('report-location-map'));
final _pin = find.byKey(const ValueKey('report-location-pin'));
const _distance = DistanceHaversine(roundResult: false);
// On the equator or along a meridian, angle equals arc length / radius.
const _degreesPerMeter = 180 / (math.pi * 6378137);
final _description = find.byWidgetPredicate(
  (widget) =>
      widget is TextField && widget.decoration?.labelText == 'Deskripsi',
);

Finder _tab(String title) => title == 'Lapor'
    ? find.byKey(const ValueKey('navigation-report-button'))
    : find.descendant(of: _bar, matching: find.text(title));

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.tap(target);
  await tester.pumpAndSettle();
}

ScrollableState _formScroll(WidgetTester tester) =>
    tester.state<ScrollableState>(
      find
          .descendant(
            of: find.byType(SingleChildScrollView).first,
            matching: find.byType(Scrollable),
          )
          .first,
    );

Future<FakeAuthService> _openApp(
  WidgetTester tester,
  ReportServices? services,
) async {
  final auth = FakeAuthService(
    const ReresikUser(uid: 'member', email: 'user@example.test'),
  );
  addTearDown(auth.dispose);
  await tester.pumpWidget(MyApp(auth: auth, reports: services));
  await tester.pumpAndSettle();
  await _tap(tester, _tab('Lapor'));
  return auth;
}

Future<void> _takePhotoAndLocate(WidgetTester tester) async {
  await _tap(tester, find.text('Buka kamera'));
  await _tap(tester, find.text('Ambil foto'));
  await _tap(tester, find.text('Ambil lokasi GPS'));
}

Future<void> _fillDetails(WidgetTester tester) async {
  await _tap(tester, find.byType(DropdownButton<WasteCategory>));
  await _tap(tester, find.text('Organik').last);
  await _tap(tester, find.byType(DropdownButton<WasteVolume>));
  await _tap(tester, find.text('Kecil').last);
  await tester.ensureVisible(_description);
  await tester.enterText(_description, 'Daun kering');
}

Future<void> _fillReview(WidgetTester tester) async {
  await _takePhotoAndLocate(tester);
  await _tap(tester, find.text('Gunakan lokasi'));
  await _fillDetails(tester);
  await _tap(tester, find.text('Tinjau laporan'));
}

void main() {
  testWidgets(
    'Lapor memerlukan foto, lokasi, kategori, volume, dan deskripsi',
    (tester) async {
      final repository = FakeReportRepository();
      await _openApp(tester, fakeReportServices(repository: repository));

      await _tap(tester, find.text('Tinjau laporan'));

      expect(find.text('Ambil foto sampah.'), findsOneWidget);
      expect(find.text('Ambil lokasi GPS sampah.'), findsOneWidget);
      expect(find.text('Pilih kategori sampah.'), findsOneWidget);
      expect(find.text('Pilih volume sampah.'), findsOneWidget);
      expect(find.text('Isi deskripsi sampah.'), findsOneWidget);
      expect(find.text('Kirim laporan'), findsNothing);
      expect(repository.submissions, isEmpty);
    },
  );

  testWidgets('Foto dan GPS dapat diulang; pengiriman ulang memakai satu ID', (
    tester,
  ) async {
    final camera = FakeReportCamera();
    final locator = FakeReportLocator()..deny = true;
    final firstSubmit = Completer<void>();
    final repository = FakeReportRepository()
      ..onSubmit = () => firstSubmit.future;
    await _openApp(
      tester,
      fakeReportServices(
        camera: camera,
        locator: locator,
        repository: repository,
      ),
    );

    await _tap(tester, find.text('Buka kamera'));
    expect(find.text('Kamera uji'), findsOneWidget);
    await _tap(tester, find.text('Ambil foto'));
    expect(camera.session?.closed, isTrue);
    expect(find.bySemanticsLabel('Pratinjau foto sampah'), findsOneWidget);
    await _tap(tester, find.text('Ambil ulang foto'));
    await _tap(tester, find.text('Tutup kamera'));
    expect(camera.session?.closed, isTrue);
    expect(find.bySemanticsLabel('Pratinjau foto sampah'), findsOneWidget);

    await _tap(tester, find.text('Ambil lokasi GPS'));
    expect(find.text('Izin lokasi ditolak.'), findsOneWidget);
    locator.deny = false;
    await _tap(tester, find.text('Ambil lokasi GPS'));
    expect(find.text('Lintang: -7.123456'), findsOneWidget);
    expect(find.text('Bujur: 112.123456'), findsOneWidget);
    expect(find.text('Akurasi GPS: ±12.5 m'), findsOneWidget);
    await _tap(tester, find.text('Gunakan lokasi'));

    await _tap(tester, find.byType(DropdownButton<WasteCategory>));
    await _tap(tester, find.text('Plastik').last);
    await _tap(tester, find.byType(DropdownButton<WasteVolume>));
    await _tap(tester, find.text('Besar').last);
    await tester.ensureVisible(_description);
    await tester.enterText(_description, '  Botol di tepi jalan  ');
    await _tap(tester, find.text('Tinjau laporan'));

    expect(find.text('Kategori: Plastik'), findsOneWidget);
    expect(find.text('Volume: Besar'), findsOneWidget);
    expect(find.text('Deskripsi: Botol di tepi jalan'), findsOneWidget);
    final send = find.widgetWithText(FilledButton, 'Kirim laporan');
    await tester.ensureVisible(send);
    await tester.tap(send);
    await tester.tap(send);
    await tester.pump();
    expect(tester.widget<FilledButton>(send).onPressed, isNull);
    expect(repository.submissions, hasLength(1));

    firstSubmit.completeError(StateError('response lost'));
    await tester.pumpAndSettle();
    expect(
      find.text('Laporan belum dapat dikonfirmasi. Coba kirim lagi.'),
      findsOneWidget,
    );
    expect(find.text('Deskripsi: Botol di tepi jalan'), findsOneWidget);
    expect(find.text('Ubah laporan'), findsNothing);
    expect(find.text('Lihat laporan'), findsNothing);
    repository.onSubmit = null;
    await _tap(tester, find.text('Coba kirim lagi'));

    expect(repository.idCalls, 1);
    expect(repository.submissions, hasLength(2));
    expect(repository.submissions.first, repository.submissions.last);
    expect(repository.submissions.first.uid, 'member');
    expect(find.text('Laporan berhasil dikirim.'), findsOneWidget);
    await _tap(tester, find.text('Buat laporan baru'));
    expect(tester.widget<TextField>(_description).controller?.text, isEmpty);
    expect(find.text('Buka kamera'), findsOneWidget);
  });

  testWidgets(
    'Laporan yang ditolak dapat diperbaiki dan dikirim dengan foto baru',
    (tester) async {
      final repository = FakeReportRepository()
        ..onSubmit = () async =>
            throw const ReportRejection('Waktu foto ditolak.');
      await _openApp(tester, fakeReportServices(repository: repository));
      await _fillReview(tester);
      await _tap(tester, find.text('Kirim laporan'));

      expect(find.text('Waktu foto ditolak.'), findsOneWidget);
      expect(find.text('Ubah laporan'), findsOneWidget);
      expect(find.text('Lihat laporan'), findsNothing);
      await _tap(tester, find.text('Ubah laporan'));
      expect(
        tester.widget<TextField>(_description).controller?.text,
        'Daun kering',
      );
      await _tap(tester, find.text('Ambil ulang foto'));
      await _tap(tester, find.text('Ambil foto'));
      await _tap(tester, find.text('Sesuaikan titik'));
      await _tap(tester, find.text('Geser ke utara 5 m'));
      await _tap(tester, find.text('Gunakan lokasi'));
      await _tap(tester, find.text('Tinjau laporan'));
      repository.onSubmit = null;
      await _tap(tester, find.text('Kirim laporan'));
      expect(find.text('Laporan berhasil dikirim.'), findsOneWidget);
      expect(repository.idCalls, 2);
      expect(
        repository.submissions.last.draft.location.latitude,
        greaterThan(repository.submissions.first.draft.location.latitude),
      );
      expect(
        repository.submissions.last.id,
        isNot(repository.submissions.first.id),
      );
    },
  );

  testWidgets('Lihat laporan is optional after a committed submission', (
    tester,
  ) async {
    final repository = FakeReportRepository()
      ..onPhoto = (_, _) async => throw StateError('missing photo');
    await _openApp(tester, fakeReportServices(repository: repository));
    await _fillReview(tester);
    await _tap(tester, find.text('Kirim laporan'));

    expect(find.widgetWithText(AppBar, 'Lapor'), findsOneWidget);
    expect(find.text('Buat laporan baru'), findsOneWidget);
    expect(find.text('Lihat laporan'), findsOneWidget);
    expect(repository.detailCalls, isEmpty);
    expect(repository.listCalls, isEmpty);
    await _tap(tester, find.text('Lihat laporan'));
    expect(find.widgetWithText(AppBar, 'Detail laporan'), findsOneWidget);
    expect(find.text('Deskripsi: Daun kering'), findsOneWidget);
    expect(find.text('Akurasi GPS: ±12.5 m'), findsOneWidget);
    final id = repository.submissions.single.id;
    expect(repository.detailCalls, [(uid: 'member', id: id)]);
    expect(repository.photoCalls, [(uid: 'member', id: id)]);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppBar, 'Aksi Saya'), findsOneWidget);
    expect(find.text('Laporan Saya'), findsOneWidget);
    expect(find.text('Detail laporan'), findsNothing);
    expect(repository.listCalls, [(uid: 'member', after: null)]);
  });

  testWidgets(
    'M4 retry keeps its original submission and opens an active report',
    (tester) async {
      final repository = FakeReportRepository()
        ..onSubmit = () async => throw StateError('response lost');
      await _openApp(tester, fakeReportServices(repository: repository));
      await _fillReview(tester);
      await _tap(tester, find.text('Kirim laporan'));

      final original = repository.submissions.single;
      final action = WorkPartyAction(
        scheduledAt: DateTime.utc(2027, 5, 2),
        timeZone: WorkPartyTimeZone.wib,
        meetingPoint: 'Balai warga',
        volunteerQuota: 12,
      );
      repository.onGet = (_, id) async => SavedReport(
        id: id,
        category: original.draft.category.label,
        volume: original.draft.volume.label,
        status: actionInProgressStatus,
        description: original.draft.description,
        location: original.draft.location,
        capturedAt: original.draft.photo.capturedAt,
        createdAt: original.draft.photo.capturedAt,
        photoPath: null,
        action: action,
      );
      repository.onPhoto = (_, _) async => throw StateError('missing photo');
      repository.onSubmit = null;
      await _tap(tester, find.text('Coba kirim lagi'));
      expect(repository.submissions, [original, original]);
      expect(find.text('Laporan berhasil dikirim.'), findsOneWidget);
      await _tap(tester, find.text('Lihat laporan'));

      expect(find.widgetWithText(StatusChip, 'Aksi Berjalan'), findsOneWidget);
      expect(find.text('Jadwal: 2 Mei 2027, 07:00 WIB'), findsOneWidget);
      expect(find.text('Mulai kerja bakti'), findsNothing);
      expect(repository.detailCalls.single.id, original.id);
      expect(repository.actionCalls, isEmpty);
    },
  );

  testWidgets('Draf tidak pasti tetap terkunci setelah upaya kirim ditolak', (
    tester,
  ) async {
    final repository = FakeReportRepository()
      ..onSubmit = () async => throw StateError('response lost');
    final auth = await _openApp(
      tester,
      fakeReportServices(repository: repository),
    );
    await _fillReview(tester);
    await _tap(tester, find.text('Kirim laporan'));
    repository.onSubmit = () async =>
        throw const ReportRejection('Izin ditolak.');
    await _tap(tester, find.text('Coba kirim lagi'));

    expect(repository.idCalls, 1);
    expect(find.text('Ubah laporan'), findsNothing);
    expect(find.text('Tinggalkan laporan'), findsNothing);
    expect(find.text('Coba kirim lagi'), findsOneWidget);
    expect(repository.submissions, hasLength(2));
    expect(repository.submissions.first, repository.submissions.last);

    auth.setUser(null);
    await tester.pumpAndSettle();
    auth.setUser(const ReresikUser(uid: 'member', email: 'user@example.test'));
    await tester.pumpAndSettle();
    await _tap(tester, _tab('Lapor'));
    expect(find.text('Coba kirim lagi'), findsNothing);
    expect(find.text('Ambil lokasi GPS'), findsOneWidget);
  });

  testWidgets(
    'Draf bertahan saat pindah tab, tetapi tidak setelah sesi berubah',
    (tester) async {
      final camera = FakeReportCamera();
      final auth = await _openApp(tester, fakeReportServices(camera: camera));
      await tester.ensureVisible(_description);
      await tester.enterText(_description, 'Draf pengguna pertama');
      await _tap(tester, find.text('Buka kamera'));
      await _tap(tester, _tab('Beranda'));
      expect(camera.session?.closed, isTrue);
      await _tap(tester, find.text('Buat laporan'));
      expect(
        tester.widget<TextField>(_description).controller?.text,
        'Draf pengguna pertama',
      );
      expect(find.text('Kamera uji'), findsNothing);

      auth.setUser(const ReresikUser(uid: 'rina', email: 'rina@example.test'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(AppBar, 'Beranda'), findsOneWidget);
      await _tap(tester, _tab('Lapor'));
      expect(tester.widget<TextField>(_description).controller?.text, isEmpty);
    },
  );

  testWidgets(
    'Kamera yang selesai dibuka setelah pindah tab langsung ditutup',
    (tester) async {
      final opening = Completer<ReportCameraSession>();
      final camera = FakeReportCamera()..onOpen = () => opening.future;
      await _openApp(tester, fakeReportServices(camera: camera));
      await tester.tap(find.text('Buka kamera'));
      await tester.pump();
      await tester.tap(_tab('Beranda'));
      await tester.pump();
      expect(camera.openingCancellation?.value, isTrue);
      final session = FakeReportCameraSession();
      opening.complete(session);
      await tester.pumpAndSettle();
      expect(session.closed, isTrue);
      await _tap(tester, find.text('Buat laporan'));
      expect(find.text('Kamera uji'), findsNothing);
    },
  );

  testWidgets(
    'Menutup permintaan kamera membuka GPS dan tinjau tanpa membuka kamera kedua',
    (tester) async {
      final opening = Completer<ReportCameraSession>();
      final camera = FakeReportCamera()..onOpen = () => opening.future;
      await _openApp(tester, fakeReportServices(camera: camera));
      await tester.tap(find.text('Buka kamera'));
      await tester.pump();
      await tester.tap(find.text('Tutup kamera'));
      await tester.pump();

      expect(camera.openingCancellation?.value, isTrue);
      expect(
        tester
            .widget<OutlinedButton>(
              find.widgetWithText(OutlinedButton, 'Buka kamera'),
            )
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Tinjau laporan'),
            )
            .onPressed,
        isNotNull,
      );
      await _tap(tester, find.text('Ambil lokasi GPS'));
      expect(find.text('Akurasi GPS: ±12.5 m'), findsOneWidget);
      await _tap(tester, find.text('Gunakan lokasi'));
      final session = FakeReportCameraSession();
      opening.complete(session);
      await tester.pumpAndSettle();
      expect(session.closed, isTrue);
      expect(
        tester
            .widget<OutlinedButton>(
              find.widgetWithText(OutlinedButton, 'Buka kamera'),
            )
            .onPressed,
        isNotNull,
      );
    },
  );

  testWidgets('GPS awal harus dipakai sebelum ditinjau, tanpa penyesuaian', (
    tester,
  ) async {
    final repository = FakeReportRepository();
    await _openApp(tester, fakeReportServices(repository: repository));
    await _takePhotoAndLocate(tester);
    expect(_miniMap, findsOneWidget);
    await _fillDetails(tester);
    await _tap(tester, find.text('Tinjau laporan'));
    expect(
      find.text('Konfirmasi lokasi dengan Gunakan lokasi.'),
      findsOneWidget,
    );
    expect(find.text('Kirim laporan'), findsNothing);
    await _tap(tester, find.text('Gunakan lokasi'));
    await _tap(tester, find.text('Tinjau laporan'));
    expect(find.text('Sumber lokasi: GPS asli'), findsOneWidget);
    expect(find.textContaining('Jarak dari GPS:'), findsNothing);
    await _tap(tester, find.text('Kirim laporan'));
    final location = repository.submissions.single.draft.location;
    expect(location.latitude, -7.123456);
    expect(location.longitude, 112.123456);
    expect(location.accuracy, 12.5);
  });

  testWidgets('Geser pin dan tombol fokus mengubah payload; kirim ulang sama', (
    tester,
  ) async {
    const fix = ReportLocation(-7.123456, 112.123456, 12.5);
    final repository = FakeReportRepository()
      ..onSubmit = () async => throw StateError('response lost');
    await _openApp(tester, fakeReportServices(repository: repository));
    await _takePhotoAndLocate(tester);
    await _tap(tester, find.text('Sesuaikan titik'));
    await tester.ensureVisible(_pin);
    await tester.pumpAndSettle();

    final camera = MapCamera.of(tester.element(find.byType(MarkerLayer)));
    expect(camera.center, LatLng(fix.latitude, fix.longitude));
    expect(camera.rotation, 0);
    expect(find.byType(TileLayer), findsOneWidget);
    expect(find.text('© OpenStreetMap contributors'), findsOneWidget);
    final map = tester.widget<FlutterMap>(find.byType(FlutterMap));
    expect(map.options.interactionOptions.flags, InteractiveFlag.none);
    expect(
      map.options.interactionOptions.keyboardOptions,
      const KeyboardOptions.disabled(),
    );

    final scroll = _formScroll(tester).position;
    final beforeScroll = scroll.pixels;
    final background = tester.getCenter(_miniMap) + const Offset(90, 0);
    await tester.dragFrom(background, const Offset(0, -65));
    await tester.pumpAndSettle();
    expect(scroll.pixels, greaterThan(beforeScroll));
    await tester.ensureVisible(_pin);
    await tester.pumpAndSettle();
    final pinStart = tester.getCenter(_pin);
    final latitudeLabel = find.text('Lintang: -7.123456');
    expect(latitudeLabel, findsOneWidget);
    final dragScroll = scroll.pixels;
    await tester.drag(_pin, const Offset(38, -29));
    await tester.pumpAndSettle();
    expect(scroll.pixels, dragScroll);
    expect(tester.getCenter(_pin).dx, closeTo(pinStart.dx + 38, 0.01));
    expect(tester.getCenter(_pin).dy, closeTo(pinStart.dy - 29, 0.01));
    expect(latitudeLabel, findsNothing);
    expect(
      MapCamera.of(tester.element(find.byType(MarkerLayer))).center,
      camera.center,
    );

    final north = find.widgetWithText(OutlinedButton, 'Geser ke utara 5 m');
    await tester.ensureVisible(north);
    final focusContext = tester.element(find.text('Geser ke utara 5 m'));
    final buttonFocus = Focus.of(focusContext);
    buttonFocus.requestFocus();
    await tester.pump();
    expect(buttonFocus.hasFocus, isTrue);
    expect(buttonFocus.canRequestFocus, isTrue);
    final beforeNudge = tester.getCenter(_pin);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(tester.getCenter(_pin).dy, lessThan(beforeNudge.dy));

    await _tap(tester, find.text('Gunakan lokasi'));
    await _fillDetails(tester);
    await _tap(tester, find.text('Tinjau laporan'));
    expect(find.text('Sumber lokasi: Titik disesuaikan'), findsOneWidget);
    expect(find.textContaining('Jarak dari GPS:'), findsOneWidget);
    await _tap(tester, find.text('Kirim laporan'));
    for (final control in [
      'Sesuaikan titik',
      'Kembalikan ke GPS',
      'Gunakan lokasi',
      'Ambil ulang lokasi GPS',
      'Ubah laporan',
    ]) {
      expect(find.text(control), findsNothing);
    }
    await _tap(tester, _tab('Beranda'));
    await _tap(tester, _tab('Lapor'));
    repository.onSubmit = null;
    await _tap(tester, find.text('Coba kirim lagi'));
    final first = repository.submissions.first;
    final last = repository.submissions.last;
    expect(first.id, last.id);
    expect(last.draft, same(first.draft));
    expect(repository.idCalls, 1);
    final corrected = last.draft.location;
    expect(corrected.accuracy, fix.accuracy);
    expect(corrected.latitude, greaterThan(fix.latitude));
    expect(corrected.longitude, greaterThan(fix.longitude));
    expect(
      _distance(
        LatLng(fix.latitude, fix.longitude),
        LatLng(corrected.latitude, corrected.longitude),
      ),
      inExclusiveRange(5, 100),
    );
  });

  testWidgets(
    'Slow vertical touch honors device slop on pin and scrolls off pin',
    (tester) async {
      tester.view.gestureSettings = GestureSettings(
        physicalTouchSlop: 8 * tester.view.devicePixelRatio,
      );
      addTearDown(tester.view.resetGestureSettings);
      await _openApp(tester, fakeReportServices());
      await _takePhotoAndLocate(tester);
      await _tap(tester, find.text('Sesuaikan titik'));
      await tester.ensureVisible(_pin);
      await tester.pumpAndSettle();

      final scroll = _formScroll(tester).position;
      final before = scroll.pixels;
      final pinStart = tester.getCenter(_pin);
      final pinDrag = await tester.startGesture(pinStart);
      for (final dy in [-4.0, -6.0, -9.0, -12.0]) {
        await pinDrag.moveBy(Offset(0, dy));
        await tester.pump(const Duration(milliseconds: 50));
      }
      await pinDrag.up();
      await tester.pumpAndSettle();
      expect(scroll.pixels, before);
      expect(tester.getCenter(_pin).dy, closeTo(pinStart.dy - 31, 0.01));

      final mapBackground = tester.getCenter(_miniMap) + const Offset(90, 0);
      final formDrag = await tester.startGesture(mapBackground);
      for (final dy in [-4.0, -6.0, -9.0, -12.0]) {
        await formDrag.moveBy(Offset(0, dy));
        await tester.pump(const Duration(milliseconds: 50));
      }
      await formDrag.up();
      await tester.pumpAndSettle();
      expect(scroll.pixels, greaterThan(before));
    },
  );

  testWidgets(
    'Kembalikan ke GPS membatalkan koreksi dan perlu konfirmasi lagi',
    (tester) async {
      final repository = FakeReportRepository();
      await _openApp(tester, fakeReportServices(repository: repository));
      await _takePhotoAndLocate(tester);
      await _tap(tester, find.text('Gunakan lokasi'));
      await _tap(tester, find.text('Sesuaikan titik'));
      await _tap(tester, find.text('Geser ke timur 5 m'));
      expect(find.text('Bujur: 112.123456'), findsNothing);
      await _tap(tester, find.text('Kembalikan ke GPS'));
      expect(find.text('Bujur: 112.123456'), findsOneWidget);
      await _fillDetails(tester);
      await _tap(tester, find.text('Tinjau laporan'));
      expect(find.text('Kirim laporan'), findsNothing);
      await _tap(tester, find.text('Gunakan lokasi'));
      await _tap(tester, find.text('Tinjau laporan'));
      expect(find.text('Sumber lokasi: GPS asli'), findsOneWidget);
      await _tap(tester, find.text('Kirim laporan'));
      expect(
        repository.submissions.single.draft.location.longitude,
        112.123456,
      );
    },
  );

  testWidgets('Pin melewati garis tanggal dan menolak geser di luar 100 m', (
    tester,
  ) async {
    const origin = LatLng(0, 179.99998);
    final locator = FakeReportLocator()
      ..onLocate = () async => const ReportLocation(0, 179.99998, 250);
    final repository = FakeReportRepository();
    await _openApp(
      tester,
      fakeReportServices(locator: locator, repository: repository),
    );
    await _takePhotoAndLocate(tester);
    await _tap(tester, find.text('Sesuaikan titik'));
    await tester.ensureVisible(_pin);
    await tester.pumpAndSettle();
    final mapCenter = tester.getCenter(_miniMap);
    final camera = MapCamera.of(tester.element(find.byType(MarkerLayer)));
    const limitWarning = 'Titik harus dalam 100 m dari lokasi GPS.';
    final center = camera.latLngToScreenOffset(origin);
    Offset project(LatLng target) =>
        camera.latLngToScreenOffset(target) - center;

    // A spherical 100.3 m meridional move near the equator is under 100 m
    // on the Vincenty ellipsoid. It must be rejected by the spherical limit.
    final northDrag = await tester.startGesture(mapCenter);
    await northDrag.moveBy(
      project(const LatLng(100.3 * _degreesPerMeter, 179.99998)),
    );
    await northDrag.up();
    await tester.pumpAndSettle();
    expect(find.text(limitWarning), findsOneWidget);
    expect(tester.getCenter(_pin), mapCenter);

    // Feed unwrapped longitudes to the projection for the adjacent world.
    final inside = project(
      const LatLng(0, 179.99998 + 99.8 * _degreesPerMeter),
    );
    final outside = project(
      const LatLng(0, 179.99998 + 100.2 * _degreesPerMeter),
    );
    final eastDrag = await tester.startGesture(mapCenter);
    await eastDrag.moveBy(inside);
    await tester.pumpAndSettle();
    expect(find.text(limitWarning), findsNothing);
    expect(find.textContaining('Bujur: -179.'), findsOneWidget);
    final lastValidPin = tester.getCenter(_pin);

    await eastDrag.moveBy(outside - inside);
    await eastDrag.up();
    await tester.pumpAndSettle();
    expect(find.text(limitWarning), findsOneWidget);
    expect(tester.getCenter(_pin), lastValidPin);

    await _tap(tester, find.text('Kembalikan ke GPS'));
    final east = find.text('Geser ke timur 5 m');
    await _tap(tester, east);
    expect(find.textContaining('Bujur: -179.'), findsOneWidget);
    expect(find.text(limitWarning), findsNothing);
    await tester.ensureVisible(_pin);
    await tester.pumpAndSettle();
    expect(
      tester.getCenter(_pin).dx,
      greaterThan(tester.getCenter(_miniMap).dx),
    );
    expect(
      tester.getCenter(_pin).dx - tester.getCenter(_miniMap).dx,
      lessThan(10),
    );
    await _tap(tester, find.text('Gunakan lokasi'));
    await _fillDetails(tester);
    await _tap(tester, find.text('Tinjau laporan'));
    expect(find.text('Jarak dari GPS: 5.0 m'), findsOneWidget);
    await _tap(tester, find.text('Kirim laporan'));
    final saved = repository.submissions.single.draft.location;
    expect(saved.longitude, inExclusiveRange(-180, -179.999));
    expect(saved.accuracy, 250);
    expect(
      saved.longitude,
      closeTo(origin.longitude + 5 * _degreesPerMeter - 360, 1e-10),
    );
  });

  testWidgets(
    'Batas Mercator menolak gerakan polar; GPS kutub tetap dapat dipakai',
    (tester) async {
      const boundary = SphericalMercator.maxLatitude;
      final locator = FakeReportLocator()
        ..onLocate = () async => const ReportLocation(boundary, 40, 7);
      final repository = FakeReportRepository();
      await _openApp(
        tester,
        fakeReportServices(locator: locator, repository: repository),
      );
      await _takePhotoAndLocate(tester);
      await _tap(tester, find.text('Sesuaikan titik'));
      final original = find.text('Lintang: ${boundary.toStringAsFixed(6)}');
      await _tap(tester, find.text('Geser ke utara 5 m'));
      expect(
        find.text('Titik tidak dapat ditampilkan di peta.'),
        findsOneWidget,
      );
      expect(original, findsOneWidget);
      await tester.ensureVisible(_pin);
      final start = tester.getCenter(_pin);
      await tester.drag(_pin, const Offset(0, -45));
      await tester.pumpAndSettle();
      expect(tester.getCenter(_pin), start);

      locator.onLocate = () async => const ReportLocation(90, 40, 7);
      await _tap(tester, find.text('Ambil ulang lokasi GPS'));
      expect(find.text('Lintang: 90.000000'), findsOneWidget);
      expect(_pin, findsNothing);
      expect(_miniMap, findsNothing);
      expect(find.text('Sesuaikan titik'), findsNothing);
      await _tap(tester, find.text('Gunakan lokasi'));
      await _fillDetails(tester);
      await _tap(tester, find.text('Tinjau laporan'));
      expect(find.text('Sumber lokasi: GPS asli'), findsOneWidget);
      await _tap(tester, find.text('Kirim laporan'));
      expect(repository.submissions.single.draft.location.latitude, 90);
    },
  );

  testWidgets(
    'Ambil ulang GPS menghapus konfirmasi sebelum hasil; hasil lama tidak pindah UID',
    (tester) async {
      final locator = FakeReportLocator();
      final auth = await _openApp(tester, fakeReportServices(locator: locator));
      await _takePhotoAndLocate(tester);
      await _tap(tester, find.text('Sesuaikan titik'));
      await _tap(tester, find.text('Geser ke barat 5 m'));
      await _tap(tester, find.text('Gunakan lokasi'));
      final failure = Completer<ReportLocation>();
      locator.onLocate = () => failure.future;
      final retake = find.text('Ambil ulang lokasi GPS');
      await tester.ensureVisible(retake);
      await tester.tap(retake);
      await tester.pump();
      expect(_miniMap, findsNothing);
      expect(find.textContaining('Bujur:'), findsNothing);
      failure.completeError(const ReportFailure('GPS gagal.'));
      await tester.pumpAndSettle();
      expect(find.text('GPS gagal.'), findsOneWidget);
      await _fillDetails(tester);
      await _tap(tester, find.text('Tinjau laporan'));
      expect(find.text('Kirim laporan'), findsNothing);
      expect(find.text('Gunakan lokasi'), findsNothing);

      locator.onLocate = () async => const ReportLocation(double.nan, 45, 7);
      await _tap(tester, find.text('Ambil lokasi GPS'));
      expect(
        find.text('Koordinat lokasi tidak valid. Coba lagi.'),
        findsOneWidget,
      );
      expect(find.text('Gunakan lokasi'), findsNothing);

      final late = Completer<ReportLocation>();
      locator.onLocate = () => late.future;
      final gps = find.text('Ambil lokasi GPS');
      await tester.ensureVisible(gps);
      await tester.tap(gps);
      await tester.pump();
      auth.setUser(const ReresikUser(uid: 'rina', email: 'rina@example.test'));
      await tester.pumpAndSettle();
      await _tap(tester, _tab('Lapor'));
      late.complete(const ReportLocation(1, 2, 3));
      await tester.pumpAndSettle();
      expect(find.text('Gunakan lokasi'), findsNothing);
      expect(find.text('Ambil lokasi GPS'), findsOneWidget);
      expect(find.text('Lintang: 1.000000'), findsNothing);
    },
  );

  testWidgets('Keluar dari akun membatalkan pembukaan kamera', (tester) async {
    final opening = Completer<ReportCameraSession>();
    final camera = FakeReportCamera()..onOpen = () => opening.future;
    final auth = await _openApp(tester, fakeReportServices(camera: camera));
    await tester.tap(find.text('Buka kamera'));
    await tester.pump();
    auth.setUser(null);
    await tester.pumpAndSettle();
    expect(camera.openingCancellation?.value, isTrue);
    expect(find.widgetWithText(FilledButton, 'Masuk'), findsOneWidget);

    final session = FakeReportCameraSession();
    opening.complete(session);
    await tester.pumpAndSettle();
    expect(session.closed, isTrue);
  });

  for (final switchTab in [false, true]) {
    testWidgets(
      'Pembatalan saat mengambil foto segera menutup kamera (pindah tab: $switchTab)',
      (tester) async {
        final camera = FakeReportCamera();
        await _openApp(tester, fakeReportServices(camera: camera));
        await _tap(tester, find.text('Buka kamera'));
        final oldSession = camera.session!;
        final photo = await oldSession.takePhoto();
        final pending = Completer<ReportPhoto>();
        oldSession.onCapture = () => pending.future;
        await tester.tap(find.text('Ambil foto'));
        await tester.pump();
        await tester.tap(
          switchTab ? _tab('Beranda') : find.text('Tutup kamera'),
        );
        await tester.pump();

        expect(oldSession.closed, isTrue);
        if (switchTab) await _tap(tester, find.text('Buat laporan'));
        await _tap(tester, find.text('Buka kamera'));
        pending.complete(photo);
        await tester.pumpAndSettle();
        expect(find.text('Kamera uji'), findsOneWidget);
        expect(find.bySemanticsLabel('Pratinjau foto sampah'), findsNothing);
        expect(camera.session?.closed, isFalse);
      },
    );
  }

  testWidgets('Penyimpanan yang belum diatur hanya menghambat Lapor', (
    tester,
  ) async {
    await _openApp(tester, null);
    expect(
      find.text(
        'Penyimpanan laporan belum dikonfigurasi. Ikuti petunjuk di README.',
      ),
      findsOneWidget,
    );
    await _tap(tester, _tab('Profil'));
    expect(find.text('user@example.test'), findsOneWidget);
    await _tap(tester, find.text('Keluar'));
    expect(find.widgetWithText(FilledButton, 'Masuk'), findsOneWidget);
  });
}
