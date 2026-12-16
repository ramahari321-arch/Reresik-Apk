import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:reresik/main.dart';
import 'package:reresik/src/auth/auth_service.dart';
import 'package:reresik/src/report/report.dart';

import 'support/fake_auth_service.dart';
import 'support/fake_report_services.dart';

final _bar = find.byKey(const ValueKey('reresik-navigation-bar'));
final _description = find.byWidgetPredicate(
  (widget) =>
      widget is TextField && widget.decoration?.labelText == 'Deskripsi',
);

Finder _tab(String title) =>
    find.descendant(of: _bar, matching: find.text(title));

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.tap(target);
  await tester.pumpAndSettle();
}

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

Future<void> _fillReview(WidgetTester tester) async {
  await _tap(tester, find.text('Buka kamera'));
  await _tap(tester, find.text('Ambil foto'));
  await _tap(tester, find.text('Ambil lokasi GPS'));
  await _tap(tester, find.byType(DropdownButton<WasteCategory>));
  await _tap(tester, find.text('Organik').last);
  await _tap(tester, find.byType(DropdownButton<WasteVolume>));
  await _tap(tester, find.text('Kecil').last);
  await tester.ensureVisible(_description);
  await tester.enterText(_description, 'Daun kering');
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
    expect(find.text('Akurasi: ±12.5 m'), findsOneWidget);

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
      await _tap(tester, find.text('Tinjau laporan'));
      repository.onSubmit = null;
      await _tap(tester, find.text('Kirim laporan'));
      expect(find.text('Laporan berhasil dikirim.'), findsOneWidget);
      expect(repository.idCalls, 2);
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
    'Hasil kirim yang tidak pasti hanya dapat ditinggalkan dengan konfirmasi',
    (tester) async {
      final repository = FakeReportRepository()
        ..onSubmit = () async => throw StateError('response lost');
      await _openApp(tester, fakeReportServices(repository: repository));
      await _fillReview(tester);
      await _tap(tester, find.text('Kirim laporan'));
      repository.onSubmit = () async =>
          throw const ReportRejection('Izin ditolak.');
      await _tap(tester, find.text('Coba kirim lagi'));

      expect(repository.idCalls, 1);
      expect(find.text('Ubah laporan'), findsNothing);
      expect(find.text('Tinggalkan laporan'), findsOneWidget);
      await _tap(tester, find.text('Tinggalkan laporan'));
      expect(
        find.textContaining('Laporan mungkin sudah tersimpan'),
        findsOneWidget,
      );
      await _tap(tester, find.text('Kembali'));
      expect(find.text('Coba kirim lagi'), findsOneWidget);
      await _tap(tester, find.text('Tinggalkan laporan'));
      await _tap(tester, find.text('Buang draf'));
      expect(find.text('Buka kamera'), findsOneWidget);
      expect(tester.widget<TextField>(_description).controller?.text, isEmpty);
      expect(repository.submissions, hasLength(2));
    },
  );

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
      expect(find.text('Akurasi: ±12.5 m'), findsOneWidget);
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
