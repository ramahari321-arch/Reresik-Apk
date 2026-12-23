import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as image;
import 'package:material_ui/material_ui.dart';
import 'package:reresik/src/report/device_report_gallery.dart';
import 'package:reresik/src/report/report.dart';
import 'package:reresik/src/report/report_screen.dart';
import 'package:reresik/src/ui/photo_viewer.dart';
import 'package:reresik/src/ui/schedule_fields.dart';

import 'support/fake_report_services.dart';

Widget _app(Widget body) => MaterialApp(
  locale: const Locale('id'),
  supportedLocales: const [Locale('id')],
  localizationsDelegates: GlobalMaterialLocalizations.delegates,
  home: Scaffold(body: body),
);

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pump();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Tanggal dipilih dari kalender Indonesia', (tester) async {
    final date = TextEditingController();
    addTearDown(date.dispose);
    await tester.pumpWidget(
      _app(
        DateField(controller: date, label: 'Tanggal', validator: (_) => null),
      ),
    );
    await _tap(tester, find.byType(DateField));
    final now = DateTime.now();
    const months = [
      'Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni', 'Juli', //
      'Agustus', 'September', 'Oktober', 'November', 'Desember',
    ];
    expect(find.text('${months[now.month - 1]} ${now.year}'), findsOneWidget);
    await tester.tap(find.text('OKE'));
    await tester.pumpAndSettle();
    String two(int value) => value.toString().padLeft(2, '0');
    expect(date.text, '${two(now.day)}-${two(now.month)}-${now.year}');

    // Closing the calendar keeps the earlier choice.
    final chosen = date.text;
    await _tap(tester, find.byType(DateField));
    await tester.tap(find.text('Batal'));
    await tester.pumpAndSettle();
    expect(date.text, chosen);
  });

  testWidgets('Jam dipilih dalam format 24 jam', (tester) async {
    final time = TextEditingController(text: '16:05');
    addTearDown(time.dispose);
    await tester.pumpWidget(
      _app(TimeField(controller: time, label: 'Jam', validator: (_) => null)),
    );
    await _tap(tester, find.byType(TimeField));
    expect(find.text('AM'), findsNothing);
    expect(find.text('PM'), findsNothing);
    await tester.tap(find.text('OKE'));
    await tester.pumpAndSettle();
    expect(time.text, '16:05');
  });

  testWidgets('Foto galeri dipakai, ditandai, dan batal tidak menghapus', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final gallery = FakeReportGallery()
      ..onPick = () async => ReportPhoto(
        image.encodeJpg(image.Image(width: 12, height: 8)),
        DateTime(2026, 12, 20, 9, 30).toUtc(),
        fromGallery: true,
      );
    final repository = FakeReportRepository();
    await tester.pumpWidget(
      _app(
        ReportScreen(
          uid: 'member',
          active: true,
          services: ReportServices(
            camera: FakeReportCamera(),
            locator: FakeReportLocator(),
            repository: repository,
            gallery: gallery,
          ),
        ),
      ),
    );
    await _tap(tester, find.text('Pilih dari galeri'));
    expect(find.text('Dari galeri · 20 Des 2026, 09:30'), findsOneWidget);

    gallery.onPick = () async => null;
    await _tap(tester, find.text('Pilih dari galeri'));
    expect(find.textContaining('Dari galeri ·'), findsOneWidget);

    gallery.onPick = () async => throw const ReportFailure('Galeri rusak.');
    await _tap(tester, find.text('Pilih dari galeri'));
    expect(find.text('Galeri rusak.'), findsOneWidget);
    expect(find.textContaining('Dari galeri ·'), findsOneWidget);

    await _tap(tester, find.text('Ambil lokasi GPS'));
    await _tap(tester, find.text('Gunakan lokasi'));
    await _tap(tester, find.text('Campuran'));
    await _tap(tester, find.text('Besar'));
    await tester.enterText(find.byType(TextField), 'Sampah campur');
    await _tap(tester, find.text('Tinjau laporan'));
    await _tap(tester, find.text('Kirim laporan'));
    expect(repository.submissions.single.draft.photo.fromGallery, isTrue);
  });

  test('Waktu foto galeri dibaca, metadata tidak ikut tersimpan', () {
    final photo = image.Image(width: 1600, height: 1200);
    photo.exif.exifIfd['DateTimeOriginal'] = image.IfdValueAscii(
      '2026:12:20 09:30:00',
    );
    photo.exif.gpsIfd.gpsLatitude = 7.77;
    final result = readGalleryPhoto(image.encodeJpg(photo))!;
    expect(result.takenAt, DateTime(2026, 12, 20, 9, 30).toUtc());
    final saved = image.decodeJpg(result.jpeg)!;
    expect(saved.width, reportPhotoMaxDimension);
    expect(saved.exif.isEmpty, isTrue);

    final future = image.Image(width: 8, height: 8);
    future.exif.exifIfd['DateTimeOriginal'] = image.IfdValueAscii(
      '2099:01:01 00:00:00',
    );
    expect(readGalleryPhoto(image.encodeJpg(future))!.takenAt, isNull);
  });

  testWidgets('Foto dibuka layar penuh dan tetap ada bila asalnya hilang', (
    tester,
  ) async {
    late ui.Image photo;
    await tester.runAsync(() async {
      final recorder = ui.PictureRecorder();
      ui.Canvas(recorder).drawRect(
        const Rect.fromLTWH(0, 0, 8, 8),
        Paint()..color = Colors.green,
      );
      photo = await recorder.endRecording().toImage(8, 8);
    });
    await tester.pumpWidget(
      _app(
        SizedBox.square(
          dimension: 200,
          child: ZoomablePhoto(image: photo, label: 'Foto sampah'),
        ),
      ),
    );
    await tester.tap(find.byType(ZoomablePhoto));
    await tester.pumpAndSettle();
    expect(find.byType(InteractiveViewer), findsOneWidget);
    photo.dispose();
    await tester.pump();
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    expect(tester.takeException(), isNull);
  });
}
