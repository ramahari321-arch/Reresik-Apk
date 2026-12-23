import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as image;
import 'package:material_ui/material_ui.dart';
import 'package:reresik/src/home/home_screen.dart';
import 'package:reresik/src/report/work_party_action.dart';
import 'package:reresik/src/sharing/public_card.dart';
import 'package:reresik/src/sharing/public_card_editor.dart';
import 'package:reresik/src/sharing/work_party_listing.dart';

final _id = 'a' * 20;

class _Cards implements PublicCardRepository {
  final cards = <String, PublicCard>{};
  final saves = <(String, PublicCardKind)>[];
  bool fails = false;

  @override
  Future<PublicCard?> get(String listingId, {bool fresh = false}) async =>
      fails ? throw StateError('offline') : cards[listingId];

  @override
  Future<void> save(
    String listingId,
    PublicCardKind kind,
    PublicCard card,
  ) async {
    if (fails) throw StateError('offline');
    saves.add((listingId, kind));
    cards[listingId] = card;
  }
}

class _Listings implements WorkPartyListingRepository {
  @override
  Future<List<WorkPartyListing>> listUpcoming(DateTime now) async => [
    for (final (index, letter) in ['a', 'b'].indexed)
      WorkPartyListing(
        id: letter * 20,
        scheduledAt: now.add(Duration(days: index + 1)),
        timeZone: WorkPartyTimeZone.wib,
        area: WorkPartyArea.sleman,
      ),
  ];
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Uint8List _jpeg({int width = 1200, int height = 900}) {
  final photo = image.Image(width: width, height: height);
  image.fill(photo, color: image.ColorRgb8(120, 90, 60));
  photo.exif.gpsIfd.gpsLatitude = 7.77;
  photo.exif.imageIfd.make = 'Kamera Uji';
  return image.encodeJpg(photo, quality: 90);
}

Future<void> _pumpEditor(
  WidgetTester tester,
  _Cards cards, {
  Future<Uint8List> Function()? loadPhoto,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: PublicCardScope(
        repository: cards,
        child: Scaffold(
          body: SingleChildScrollView(
            child: PublicCardEditor(
              listingId: _id,
              kind: PublicCardKind.workParty,
              audience: 'semua akun yang masuk',
              loadPhoto: loadPhoto,
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  test('Salinan foto kecil dan tanpa metadata', () {
    final original = _jpeg();
    expect(image.decodeJpg(original)!.exif.imageIfd.make, 'Kamera Uji');
    final small = shrinkPublicPhoto(original)!;
    final decoded = image.decodeJpg(small)!;
    expect((decoded.width, decoded.height), (640, 480));
    expect(small.length, lessThanOrEqualTo(publicCardPhotoByteLimit));
    expect(decoded.exif.isEmpty, isTrue);
    expect(
      () => shrinkPublicPhoto(Uint8List.fromList([1, 2, 3])),
      throwsA(isA<image.ImageException>()),
    );
  });

  test('Judul diperiksa seperti di rules', () {
    expect(publicCardTitleError('  '), isNotNull);
    expect(publicCardTitleError('x' * 81), isNotNull);
    expect(publicCardTitleError(' Bersih Selokan '), isNull);
  });

  testWidgets('Foto tetap privat kecuali pemilik menyalakannya', (
    tester,
  ) async {
    final cards = _Cards();
    var reads = 0;
    await _pumpEditor(
      tester,
      cards,
      loadPhoto: () async {
        reads++;
        return _jpeg();
      },
    );
    await tester.enterText(find.byType(TextField), '  Bersih Selokan  ');
    await tester.pump();
    await tester.tap(find.text('Simpan tampilan'));
    await tester.pumpAndSettle();
    expect(reads, 0);
    expect(cards.saves, [(_id, PublicCardKind.workParty)]);
    expect(cards.cards[_id]!.title, 'Bersih Selokan');
    expect(cards.cards[_id]!.photo, isNull);
    expect(find.textContaining('Foto tetap privat'), findsOneWidget);
  });

  testWidgets('Mematikan foto menghapus salinan publik', (tester) async {
    final cards = _Cards()
      ..cards[_id] = PublicCard(
        title: 'Judul',
        photo: shrinkPublicPhoto(_jpeg()),
      );
    await _pumpEditor(tester, cards, loadPhoto: () async => _jpeg());
    expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);
    await tester.ensureVisible(find.byType(Switch));
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Simpan tampilan'));
    await tester.tap(find.text('Simpan tampilan'));
    await tester.pumpAndSettle();
    expect(cards.cards[_id]!.photo, isNull);
  });

  testWidgets('Judul kosong dan server gagal tidak dianggap tersimpan', (
    tester,
  ) async {
    final cards = _Cards()..cards[_id] = const PublicCard(title: 'Lama');
    await _pumpEditor(tester, cards);
    await tester.enterText(find.byType(TextField), '   ');
    await tester.pump();
    await tester.tap(find.text('Simpan tampilan'));
    await tester.pumpAndSettle();
    expect(find.text('Isi judul.'), findsOneWidget);
    expect(cards.saves, isEmpty);

    await tester.enterText(find.byType(TextField), 'Baru');
    await tester.pump();
    cards.fails = true;
    await tester.tap(find.text('Simpan tampilan'));
    await tester.pumpAndSettle();
    expect(find.text('Belum tersimpan. Coba lagi.'), findsOneWidget);
    expect(cards.cards[_id]!.title, 'Lama');
  });

  testWidgets('Beranda menampilkan dan mencari judul', (tester) async {
    final cards = _Cards()
      ..cards[_id] = const PublicCard(title: 'Bersih Selokan Mataram');
    await tester.pumpWidget(
      MaterialApp(
        home: PublicCardScope(
          repository: cards,
          child: Scaffold(
            body: HomeScreen(
              listings: _Listings(),
              onOpenListing: (_) {},
              onOpenCampaign: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Bersih Selokan Mataram'), findsOneWidget);
    // The listing without a card falls back to its area.
    expect(find.text('Kabupaten Sleman'), findsNWidgets(2));
    await tester.enterText(find.byType(TextField), 'selokan');
    await tester.pumpAndSettle();
    expect(find.text('1 aksi terbuka'), findsOneWidget);
    expect(find.text('Bersih Selokan Mataram'), findsOneWidget);
  });
}
