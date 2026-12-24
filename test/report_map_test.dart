import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:reresik/main.dart';
import 'package:reresik/src/auth/auth_service.dart';
import 'package:reresik/src/report/report.dart';

import 'support/fake_auth_service.dart';
import 'support/fake_report_services.dart';

const _member = ReresikUser(uid: 'member', email: 'member@example.test');
const _other = ReresikUser(uid: 'other', email: 'other@example.test');
const _location = ReportLocation(-7.12, 112.12, 12.5);
const _empty = 'Belum ada laporan untuk ditampilkan di peta.';
const _unavailable = 'Peta laporan tidak dapat dimuat.';

class _Cursor implements ReportCursor {}

SavedReport _report(int number, {ReportLocation location = _location}) =>
    SavedReport(
      id: 'member_$number',
      category: 'Kategori $number',
      volume: 'Kecil',
      status: 'Dilaporkan',
      description: 'Deskripsi $number',
      location: location,
      capturedAt: DateTime.utc(2026, 12, 15),
      createdAt: DateTime.utc(2026, 12, 16, 0, 0, number),
      photoPath: 'reports/member/member_$number/before.jpg',
    );

Finder _tab(String title) => title == 'Lapor'
    ? find.byKey(const ValueKey('navigation-report-button'))
    : find.descendant(
        of: find.byKey(const ValueKey('reresik-navigation-bar')),
        matching: find.text(title),
      );

Finder _pin(int number) => find.byKey(ValueKey('report-pin-member_$number'));
Finder _mapReport(int number) =>
    find.byKey(ValueKey('map-report-member_$number'));
Finder get _map => find.byKey(const ValueKey('own-report-map'));
Finder get _more => find.widgetWithText(OutlinedButton, 'Muat lebih banyak');

Future<FakeAuthService> _open(
  WidgetTester tester,
  FakeReportRepository? repository,
) async {
  final auth = FakeAuthService(_member);
  addTearDown(auth.dispose);
  await tester.pumpWidget(
    MyApp(
      auth: auth,
      reports: repository == null
          ? null
          : fakeReportServices(repository: repository),
    ),
  );
  await tester.pumpAndSettle();
  return auth;
}

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.tap(target);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Peta loads lazily and retains results across tab switches', (
    tester,
  ) async {
    final pending = Completer<ReportPage>();
    final repository = FakeReportRepository()
      ..onList = (_, _) => pending.future;
    await _open(tester, repository);
    await _tap(tester, _tab('Lapor'));
    expect(repository.listCalls, isEmpty);

    await tester.tap(_tab('Peta'));
    await tester.pump();
    expect(find.text('Peta laporan saya'), findsOneWidget);
    expect(find.textContaining('latar butuh internet'), findsOneWidget);
    await tester.tap(_tab('Peta'));
    await tester.pump();
    await tester.tap(_tab('Profil'));
    await tester.pump();
    pending.complete(ReportPage([_report(1)]));
    await tester.pumpAndSettle();
    expect(_pin(1), findsNothing);
    await _tap(tester, _tab('Peta'));
    expect(_pin(1), findsOneWidget);
    expect(find.byType(TileLayer), findsOneWidget);
    expect(find.text('© OpenStreetMap contributors'), findsOneWidget);
    expect(repository.listCalls, [(uid: 'member', after: null)]);
    expect(repository.detailCalls, isEmpty);
    expect(repository.photoCalls, isEmpty);
  });

  testWidgets('Peta leaves route primary scroll controller to other lists', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    try {
      final report = _report(1);
      final repository = FakeReportRepository()
        ..onList = (_, _) async => ReportPage([report]);
      await _open(tester, repository);
      await _tap(tester, _tab('Peta'));
      final routeController = PrimaryScrollController.of(tester.element(_map));

      await _tap(tester, _pin(1));
      expect(find.widgetWithText(AppBar, 'Detail laporan'), findsOneWidget);
      expect(routeController.positions, hasLength(1));
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('Peta disables gesture and Ctrl-key cursor rotation', (
    tester,
  ) async {
    final repository = FakeReportRepository()
      ..onList = (_, _) async => ReportPage([_report(1)]);
    await _open(tester, repository);
    await _tap(tester, _tab('Peta'));

    final options = tester.widget<FlutterMap>(_map).options.interactionOptions;
    expect(
      InteractiveFlag.hasFlag(options.flags, InteractiveFlag.rotate),
      isFalse,
    );
    expect(options.keyboardOptions.enableQERotating, isFalse);
    final triggersRotation =
        options.cursorKeyboardRotationOptions.isKeyTrigger ??
        CursorKeyboardRotationOptions.defaultTriggerKeys.contains;
    expect(triggersRotation(LogicalKeyboardKey.controlLeft), isFalse);
  });

  testWidgets('Peta follows server cursors, deduplicates, caps and refreshes', (
    tester,
  ) async {
    final cursor1 = _Cursor();
    final cursor2 = _Cursor();
    final cursor3 = _Cursor();
    final pending = Completer<ReportPage>();
    final repository = FakeReportRepository()
      ..onList = (_, after) async {
        if (after == null) {
          return ReportPage(
            List.generate(20, (index) => _report(61 - index)),
            next: cursor1,
          );
        }
        if (after == cursor1) return pending.future;
        if (after == cursor2) {
          return ReportPage(
            List.generate(20, (index) => _report(23 - index)),
            next: cursor3,
          );
        }
        throw StateError('Peta must stop after the third page');
      };
    await _open(tester, repository);
    await _tap(tester, _tab('Peta'));
    expect(_pin(42), findsOneWidget);
    expect(_pin(41), findsNothing);
    expect(repository.listCalls, [(uid: 'member', after: null)]);

    await tester.ensureVisible(_more);
    await tester.tap(_more);
    await tester.tap(_more);
    await tester.pump();
    expect(repository.listCalls, [
      (uid: 'member', after: null),
      (uid: 'member', after: cursor1),
    ]);
    pending.complete(
      ReportPage(
        List.generate(20, (index) => _report(42 - index)),
        next: cursor2,
      ),
    );
    await tester.pumpAndSettle();
    expect(_pin(42), findsOneWidget);
    expect(_pin(23), findsOneWidget);
    await _tap(tester, _more);
    expect(_pin(23), findsOneWidget);
    expect(_pin(4), findsOneWidget);
    expect(
      tester.widget<MarkerLayer>(find.byType(MarkerLayer)).markers,
      hasLength(58),
    );
    expect(_more, findsNothing);
    expect(find.textContaining('riwayat lengkap di Aksi Saya'), findsOneWidget);
    expect(repository.listCalls.last, (uid: 'member', after: cursor2));
    expect(repository.listCalls, hasLength(3));
    expect(repository.detailCalls, isEmpty);
    expect(repository.photoCalls, isEmpty);

    repository.onList = (_, _) async =>
        ReportPage([_report(62)], next: cursor1);
    await _tap(tester, find.byTooltip('Segarkan'));
    expect(repository.listCalls.last, (uid: 'member', after: null));
    expect(_pin(62), findsOneWidget);
    expect(_pin(61), findsNothing);
    expect(_more, findsOneWidget);
  });

  testWidgets('Peta distinguishes loading, unavailable and empty results', (
    tester,
  ) async {
    final pending = Completer<ReportPage>();
    final repository = FakeReportRepository()
      ..onList = (_, _) => pending.future;
    await _open(tester, repository);
    await tester.tap(_tab('Peta'));
    await tester.pump();
    expect(find.bySemanticsLabel('Memuat peta laporan'), findsOneWidget);
    expect(find.text(_empty), findsNothing);

    pending.completeError(StateError('offline'));
    await tester.pumpAndSettle();
    expect(find.text(_unavailable), findsOneWidget);
    expect(find.text(_empty), findsNothing);
    expect(_map, findsNothing);

    repository.onList = (_, _) async => const ReportPage([]);
    await _tap(tester, find.text('Coba lagi'));
    expect(find.text(_empty), findsOneWidget);
    expect(find.text(_unavailable), findsNothing);
    expect(_more, findsNothing);
  });

  testWidgets('Peta without repository shows unavailable state', (
    tester,
  ) async {
    await _open(tester, null);
    await _tap(tester, _tab('Peta'));
    expect(
      find.text('Penyimpanan laporan belum dikonfigurasi.'),
      findsOneWidget,
    );
    expect(find.text(_empty), findsNothing);
    expect(find.byTooltip('Segarkan'), findsNothing);
  });

  testWidgets('Peta keeps pins after refresh and load-more failure', (
    tester,
  ) async {
    final cursor = _Cursor();
    final repository = FakeReportRepository()
      ..onList = (_, _) async => ReportPage([_report(2)], next: cursor);
    await _open(tester, repository);
    await _tap(tester, _tab('Peta'));

    repository.onList = (_, _) async => throw StateError('offline');
    await _tap(tester, _more);
    expect(_pin(2), findsOneWidget);
    expect(find.text('Laporan berikutnya tidak dapat dimuat.'), findsOneWidget);
    repository.onList = (_, _) async => ReportPage([_report(1)]);
    await _tap(tester, find.text('Coba lagi'));
    expect(repository.listCalls.last, (uid: 'member', after: cursor));
    expect(_pin(1), findsOneWidget);
    expect(_pin(2), findsOneWidget);

    repository.onList = (_, _) async => throw StateError('offline');
    await _tap(tester, find.byTooltip('Segarkan'));
    expect(find.text('Peta laporan tidak dapat disegarkan.'), findsOneWidget);
    expect(_pin(1), findsOneWidget);
    expect(_pin(2), findsOneWidget);
    expect(find.text(_empty), findsNothing);
    repository.onList = (_, _) async => const ReportPage([]);
    await _tap(tester, find.text('Coba lagi'));
    expect(repository.listCalls.last, (uid: 'member', after: null));
    expect(find.text(_empty), findsOneWidget);
    expect(_map, findsNothing);
  });

  testWidgets('Both Back controls restore Peta viewport and loaded pages', (
    tester,
  ) async {
    final cursor = _Cursor();
    final report = _report(2);
    final newerUnplottable = _report(
      3,
      location: const ReportLocation(90, 0, 1),
    );
    final repository = FakeReportRepository()
      ..onList = (_, after) async {
        return after == null
            ? ReportPage([newerUnplottable, report], next: cursor)
            : ReportPage([
                _report(1, location: const ReportLocation(30, 0, 1)),
              ]);
      }
      ..onGet = (_, _) async {
        return report;
      }
      ..onPhoto = (_, _) async => throw StateError('photo unavailable');
    await _open(tester, repository);
    await _tap(tester, _tab('Peta'));
    final marker = find.bySemanticsLabel('Kategori 2 · Dilaporkan');
    expect(marker, findsOneWidget);
    final semantics = tester.widget<Semantics>(_pin(2)).properties;
    expect(semantics.button, isTrue);
    expect(semantics.onTap, isNotNull);
    final point = tester
        .widget<MarkerLayer>(find.byType(MarkerLayer))
        .markers
        .single
        .point;
    expect(point.latitude, report.location.latitude);
    expect(point.longitude, report.location.longitude);
    expect(
      (tester.getCenter(_pin(2)) - tester.getCenter(_map)).distance,
      lessThan(1),
    );
    expect(_pin(3), findsNothing);
    expect(repository.detailCalls, isEmpty);
    expect(repository.photoCalls, isEmpty);

    final mapOrigin = tester.getTopLeft(_map);
    await tester.timedDragFrom(
      tester.getCenter(_map) + const Offset(-110, -40),
      const Offset(80, 25),
      const Duration(milliseconds: 500),
    );
    await tester.pumpAndSettle();
    final panned = tester.getCenter(_pin(2)) - tester.getTopLeft(_map);
    expect(
      (panned - (tester.getCenter(_map) - mapOrigin)).distance,
      greaterThan(20),
    );
    await _tap(tester, _more);
    expect(tester.getCenter(_pin(2)) - tester.getTopLeft(_map), panned);

    // The newest report starts selected, so the first tap only selects.
    await _tap(tester, _pin(2));
    expect(repository.detailCalls, isEmpty);
    for (final systemBack in [false, true]) {
      await _tap(tester, _pin(2));
      expect(find.text('Deskripsi\nDeskripsi 2'), findsOneWidget);
      expect(_pin(2), findsNothing);
      expect(repository.detailCalls.last, (uid: 'member', id: report.id));
      expect(repository.photoCalls.last, (uid: 'member', id: report.id));
      if (systemBack) {
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
      } else {
        await _tap(tester, find.byTooltip('Kembali ke peta'));
      }
      expect(find.text('Peta laporan saya'), findsOneWidget);
      expect(tester.getCenter(_pin(2)) - tester.getTopLeft(_map), panned);
      expect(_more, findsNothing);
      expect(repository.listCalls, hasLength(2));
    }
    expect(repository.detailCalls, hasLength(2));
    expect(repository.photoCalls, hasLength(2));

    final refreshed = _report(4, location: const ReportLocation(-6, 106, 5));
    repository.onList = (_, _) async => ReportPage([refreshed]);
    await _tap(tester, find.byTooltip('Segarkan'));
    expect(_pin(2), findsNothing);
    expect(
      (tester.getCenter(_pin(4)) - tester.getCenter(_map)).distance,
      lessThan(1),
    );
  });

  testWidgets('Peta fallback opens every overlapping or unplottable report', (
    tester,
  ) async {
    final reports = [
      _report(3, location: const ReportLocation(-7.12, 181, 1)),
      _report(2),
      _report(1),
    ];
    final repository = FakeReportRepository()
      ..onList = (_, _) async {
        return ReportPage(reports);
      }
      ..onGet = (_, id) async {
        return reports.singleWhere((report) => report.id == id);
      }
      ..onPhoto = (_, _) async => throw StateError('photo unavailable');
    await _open(tester, repository);
    await _tap(tester, _tab('Peta'));
    expect(tester.getCenter(_pin(1)), tester.getCenter(_pin(2)));
    expect(_pin(3), findsNothing);
    expect(
      find.text('1 lokasi tidak dapat ditampilkan di peta.'),
      findsOneWidget,
    );
    expect(repository.photoCalls, isEmpty);

    for (final number in [3, 2, 1]) {
      await tester.dragUntilVisible(
        _mapReport(number),
        find.byType(PageView),
        const Offset(-300, 0),
      );
      await tester.pumpAndSettle();
      await tester.tap(_mapReport(number));
      await tester.pumpAndSettle();
      expect(find.text('Deskripsi\nDeskripsi $number'), findsOneWidget);
      await _tap(tester, find.byTooltip('Kembali ke peta'));
    }
    expect(repository.listCalls, hasLength(1));
    expect(repository.detailCalls.map((call) => call.id), [
      'member_3',
      'member_2',
      'member_1',
    ]);
  });

  testWidgets('Unplottable reports are distinct from empty Peta', (
    tester,
  ) async {
    final repository = FakeReportRepository()
      ..onList = (_, _) async => ReportPage([
        _report(1, location: const ReportLocation(double.nan, 112, 1)),
      ]);
    await _open(tester, repository);
    await _tap(tester, _tab('Peta'));
    expect(
      find.text('1 lokasi tidak dapat ditampilkan di peta.'),
      findsOneWidget,
    );
    expect(find.text(_empty), findsNothing);
    expect(_map, findsNothing);
    expect(_mapReport(1), findsOneWidget);
  });

  for (final signOut in [false, true]) {
    testWidgets('Peta drops late pages on UID change (logout: $signOut)', (
      tester,
    ) async {
      final cursor = _Cursor();
      final pending = Completer<ReportPage>();
      final repository = FakeReportRepository()
        ..onList = (uid, after) async {
          if (uid != 'member') return const ReportPage([]);
          if (after != null) return pending.future;
          return ReportPage([_report(2)], next: cursor);
        };
      final auth = await _open(tester, repository);
      await _tap(tester, _tab('Peta'));
      expect(_pin(2), findsOneWidget);
      await tester.ensureVisible(_more);
      await tester.tap(_more);
      await tester.pump();
      expect(repository.listCalls.last, (uid: 'member', after: cursor));

      if (signOut) {
        await _tap(tester, _tab('Profil'));
        await tester.ensureVisible(find.text('Keluar'));
        await tester.pump();
        await _tap(tester, find.text('Keluar'));
        expect(find.widgetWithText(FilledButton, 'Masuk'), findsOneWidget);
      }
      auth.setUser(_other);
      await tester.pumpAndSettle();
      await _tap(tester, _tab('Peta'));
      pending.complete(ReportPage([_report(1)]));
      await tester.pumpAndSettle();
      expect(find.text(_empty), findsOneWidget);
      expect(_pin(2), findsNothing);
      expect(_pin(1), findsNothing);
      expect(repository.listCalls.last, (uid: 'other', after: null));
    });
  }
}
