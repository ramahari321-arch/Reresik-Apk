import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:reresik/main.dart';
import 'package:reresik/src/auth/auth_service.dart';
import 'package:reresik/src/report/report.dart';

import 'support/fake_auth_service.dart';
import 'support/fake_report_services.dart';

const _member = ReresikUser(uid: 'member', email: 'user@example.test');
const _other = ReresikUser(uid: 'other', email: 'other@example.test');

class _Cursor implements ReportCursor {}

SavedReport _report(int number, {String uid = 'member'}) => SavedReport(
  id: '${uid}_$number',
  category: 'Kategori $number',
  volume: 'Kecil',
  status: 'Dilaporkan',
  description: 'Deskripsi akun $uid',
  location: const ReportLocation(-7.123456, 112.123456, 12.5),
  capturedAt: DateTime.utc(2026, 12, 15),
  createdAt: DateTime.utc(2026, 12, 16, 0, 0, number),
  photoPath: 'reports/$uid/${uid}_$number/before.jpg',
);

Finder _tab(String title) => find.descendant(
  of: find.byKey(const ValueKey('reresik-navigation-bar')),
  matching: find.text(title),
);

Future<FakeAuthService> _open(
  WidgetTester tester,
  FakeReportRepository repository,
) async {
  final auth = FakeAuthService(_member);
  addTearDown(auth.dispose);
  await tester.pumpWidget(
    MyApp(
      auth: auth,
      reports: fakeReportServices(repository: repository),
    ),
  );
  await tester.pumpAndSettle();
  await _tap(tester, _tab('Aksi Saya'));
  return auth;
}

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.tap(target);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Report list has manual refresh and an empty state', (
    tester,
  ) async {
    await _open(tester, FakeReportRepository());

    expect(find.byKey(const ValueKey('my-reports-list')), findsOneWidget);
    expect(find.text('Belum ada laporan'), findsOneWidget);
    expect(find.text('Muat lebih banyak'), findsNothing);
    await _tap(tester, find.byTooltip('Segarkan'));
    expect(find.text('Belum ada laporan'), findsOneWidget);
  });

  testWidgets('History pages use a cursor and refresh starts over', (
    tester,
  ) async {
    final cursor = _Cursor();
    final pending = Completer<ReportPage>();
    final repository = FakeReportRepository()
      ..onList = (_, after) async => after == null
          ? ReportPage(
              List.generate(20, (index) => _report(21 - index)),
              next: cursor,
            )
          : pending.future;
    await _open(tester, repository);

    expect(find.text('Kategori 21'), findsOneWidget);
    expect(repository.listCalls, [(uid: 'member', after: null)]);
    final list = find
        .descendant(
          of: find.byKey(const ValueKey('my-reports-list')),
          matching: find.byType(Scrollable),
        )
        .first;
    final loadMore = find.widgetWithText(OutlinedButton, 'Muat lebih banyak');
    await tester.scrollUntilVisible(loadMore, 450, scrollable: list);
    // Clear of the floating navigation bar.
    await tester.drag(list, const Offset(0, -200));
    await tester.pump();
    await tester.tap(loadMore);
    await tester.tap(loadMore);
    await tester.pump();
    expect(repository.listCalls, [
      (uid: 'member', after: null),
      (uid: 'member', after: cursor),
    ]);
    pending.complete(ReportPage([_report(1)]));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Kategori 1'),
      250,
      scrollable: list,
    );
    expect(loadMore, findsNothing);
    expect(repository.detailCalls, isEmpty);
    expect(repository.photoCalls, isEmpty);

    repository.onList = (_, _) async => ReportPage([_report(22)]);
    await _tap(tester, find.byTooltip('Segarkan'));
    expect(repository.listCalls.last, (uid: 'member', after: null));
    expect(find.text('Kategori 22'), findsOneWidget);
    expect(find.text('Kategori 1'), findsNothing);
  });

  testWidgets('Photo failure and retry leave detail metadata visible', (
    tester,
  ) async {
    final report = _report(7);
    final repository = FakeReportRepository()
      ..onList = (_, _) async {
        return ReportPage([report]);
      }
      ..onGet = (_, _) async {
        return report;
      }
      ..onPhoto = (_, _) async => throw StateError('missing photo');
    await _open(tester, repository);
    expect(repository.photoCalls, isEmpty);
    await _tap(tester, find.text('Kategori 7'));

    expect(find.text('Deskripsi\nDeskripsi akun member'), findsOneWidget);
    expect(find.text('Foto laporan tidak dapat dimuat.'), findsOneWidget);
    expect(find.text('Mulai kerja bakti'), findsOneWidget);
    repository.onPhoto = (_, _) async =>
        Uint8List.fromList([0xff, 0xd8, 0xff, 0xd9]);
    await _tap(tester, find.text('Coba muat foto lagi'));
    expect(find.text('Foto laporan tidak dapat dimuat.'), findsOneWidget);
    expect(repository.detailCalls, [(uid: 'member', id: report.id)]);
    expect(
      repository.photoCalls,
      List.filled(2, (uid: 'member', id: report.id)),
    );

    await _tap(tester, find.byTooltip('Kembali ke daftar laporan'));
    expect(find.byKey(const ValueKey('my-reports-list')), findsOneWidget);
    expect(repository.listCalls, hasLength(2));
  });

  for (final signOut in [false, true]) {
    testWidgets('Account switch discards a late photo (sign out: $signOut)', (
      tester,
    ) async {
      final report = _report(7);
      final pending = Completer<ReportPhoto>();
      final repository = FakeReportRepository()
        ..onList = (uid, _) async {
          return ReportPage(uid == 'member' ? [report] : []);
        }
        ..onGet = (_, _) async {
          return report;
        }
        ..onPhoto = (_, _) async => (await pending.future).jpeg;
      final auth = await _open(tester, repository);
      await tester.tap(find.text('Kategori 7'));
      await tester.pump();
      await tester.pump();
      expect(find.text('Deskripsi\nDeskripsi akun member'), findsOneWidget);
      expect(find.bySemanticsLabel('Memuat foto laporan'), findsOneWidget);

      if (signOut) {
        await _tap(tester, _tab('Profil'));
        await tester.ensureVisible(find.text('Keluar'));
        await tester.pump();
        await _tap(tester, find.text('Keluar'));
        expect(find.widgetWithText(FilledButton, 'Masuk'), findsOneWidget);
        expect(find.byKey(const ValueKey('my-reports-list')), findsNothing);
      }

      auth.setUser(_other);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('page-home')), findsOneWidget);
      await _tap(tester, _tab('Aksi Saya'));
      pending.complete(await FakeReportCameraSession().takePhoto());
      await tester.pumpAndSettle();
      expect(find.text('Belum ada laporan'), findsOneWidget);
      expect(find.text('Deskripsi\nDeskripsi akun member'), findsNothing);
      expect(find.bySemanticsLabel('Foto sampah'), findsNothing);
      expect(repository.listCalls.last, (uid: 'other', after: null));
    });
  }
}
