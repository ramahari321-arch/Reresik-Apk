import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:reresik/main.dart';
import 'package:reresik/src/auth/auth_service.dart';
import 'package:reresik/src/report/report.dart';
import 'package:reresik/src/report/work_party_action.dart';
import 'package:reresik/src/sharing/report_sharing_section.dart';
import 'package:reresik/src/sharing/work_party_feed.dart';
import 'package:reresik/src/sharing/work_party_listing.dart';
import 'package:reresik/src/sharing/work_party_link.dart';

import 'support/fake_auth_service.dart';
import 'support/fake_report_services.dart';

const _owner = ReresikUser(uid: 'owner', email: 'owner@example.test');
const _viewer = ReresikUser(uid: 'viewer', email: 'viewer@example.test');
const _id = 'ABCDEFGHIJKLMNOP1234';
const _otherId = 'ABCDEFGHIJKLMNOP5678';
final _action = WorkPartyAction(
  scheduledAt: DateTime.now().add(const Duration(days: 1)),
  timeZone: WorkPartyTimeZone.wita,
  meetingPoint: 'Titik temu privat',
  volunteerQuota: 37,
);
final _report = SavedReport(
  id: 'owner_report',
  category: 'Plastik',
  volume: 'Kecil',
  status: actionInProgressStatus,
  description: 'Deskripsi privat',
  location: const ReportLocation(-7.12, 110.12, 12.5),
  capturedAt: DateTime.utc(2026, 12, 15),
  createdAt: DateTime.utc(2026, 12, 16),
  photoPath: null,
  action: _action,
);

final _listing = WorkPartyListing(
  id: _id,
  scheduledAt: _action.scheduledAt,
  timeZone: _action.timeZone,
  area: WorkPartyArea.sleman,
);

class _Listings implements WorkPartyListingRepository {
  final reads = <String>[];
  int feedReads = 0;
  final candidates = <WorkPartyListingCandidate>[];
  Future<WorkPartyListing?> Function(String id)? onGet;
  Future<List<WorkPartyListing>> Function()? onList;
  Future<WorkPartyPublication?> Function()? onCheck;
  Future<WorkPartyPublication> Function(WorkPartyListingCandidate)? onPublish;
  Future<void> Function(String id)? onWithdraw;
  List<WorkPartyListing> upcoming = [];

  @override
  String newId() => _id;

  @override
  Future<WorkPartyListing?> get(String id) async {
    reads.add(id);
    return onGet?.call(id);
  }

  @override
  Future<List<WorkPartyListing>> listUpcoming(DateTime now) async {
    feedReads++;
    final load = onList;
    return load == null ? upcoming : load();
  }

  @override
  Future<WorkPartyPublication?> checkPublication(
    String uid,
    String reportId,
  ) async => onCheck?.call();

  @override
  Future<WorkPartyPublication> publish(
    String uid,
    String reportId,
    WorkPartyListingCandidate candidate,
  ) {
    candidates.add(candidate);
    return onPublish!(candidate);
  }

  @override
  Future<void> withdraw(String uid, String reportId, String listingId) =>
      onWithdraw!(listingId);
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  test(
    'URL validates exactly one strict listing ID and preserves app path',
    () {
      final uri = Uri.parse('https://example.test:8443/reresik/?lang=id#old');
      expect(workPartyListingIdFromUri(uri), isNull);
      expect(
        workPartyShareUri(uri, _id).toString(),
        'https://example.test:8443/reresik/?kerja-bakti=$_id',
      );
      final encodedPath = Uri.parse('https://example.test/a%2Fb/');
      expect(workPartyShareUri(encodedPath, _id).path, encodedPath.path);
      final opened = withWorkPartyListingId(uri, _id);
      expect(workPartyListingIdFromUri(opened), _id);
      expect(withWorkPartyListingId(opened, null), uri);
      for (final query in [
        'kerja-bakti=$_id&kerja-bakti=$_id',
        'kerja-bakti=$_id&kerja%2Dbakti=$_otherId',
        'kerja-bakti=${_id}0',
        'kerja-bakti=${_id.substring(1)}',
        'kerja-bakti=$_id%0A',
        'kerja-bakti=%20$_id',
        'kerja-bakti=${_id.substring(1)}_',
      ]) {
        expect(workPartyListingIdFromUri(uri.replace(query: query)), isNull);
      }
    },
  );

  test(
    'Projection preserves exact Firestore timestamp and only approved fields',
    () {
      final timestamp = Timestamp(1800000000, 123456789);
      final fields = workPartyListingFields(
        timestamp,
        'WITA',
        WorkPartyArea.outsideDiy,
      );
      expect(fields, {
        'scheduledAt': timestamp,
        'timeZone': 'WITA',
        'areaCode': 'outside_diy',
      });
      expect(identical(fields['scheduledAt'], timestamp), isTrue);
      expect(
        () => WorkPartyListing.fromFields(_id, {...fields, 'uid': 'owner'}),
        throwsFormatException,
      );
      expect(
        () => WorkPartyListing.fromFields(_id, {
          ...fields,
          'areaCode': 'Secret address',
        }),
        throwsFormatException,
      );
      expect(
        WorkPartyListing.fromFields(_id, fields).area.label,
        'Di luar DI Yogyakarta',
      );
    },
  );

  testWidgets('Owner sees sharing opt-in for a future work party', (
    tester,
  ) async {
    final auth = FakeAuthService(_owner);
    addTearDown(auth.dispose);
    final reports = FakeReportRepository()
      ..onList = ((_, _) async => ReportPage([_report]))
      ..onGet = ((_, _) async => _report)
      ..onPhoto = ((_, _) async => throw StateError('missing photo'));
    await tester.pumpWidget(
      MyApp(
        auth: auth,
        reports: fakeReportServices(repository: reports),
        listings: _Listings(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Aksi Saya'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Plastik'));
    await tester.pumpAndSettle();
    expect(find.text('Bagikan aksi'), findsOneWidget);
  });

  testWidgets(
    'Direct destination waits for login and discards prior account reads',
    (tester) async {
      final auth = FakeAuthService();
      addTearDown(auth.dispose);
      final firstRead = Completer<WorkPartyListing?>();
      final listings = _Listings()..onGet = (_) => firstRead.future;
      await tester.pumpWidget(
        MyApp(auth: auth, listings: listings, initialListingId: _id),
      );
      await tester.pumpAndSettle();
      expect(listings.reads, isEmpty);
      auth.setUser(_viewer);
      await tester.pump();
      await tester.pump();
      expect(listings.reads, [_id]);

      await tester.tap(find.text('Profil'));
      await tester.pumpAndSettle();
      await _tap(tester, find.text('Keluar'));
      listings.onGet = (_) async => null;
      auth.setUser(_owner);
      await tester.pumpAndSettle();
      expect(find.text('Aksi terbuka tidak tersedia.'), findsOneWidget);
      firstRead.complete(_listing);
      await tester.pumpAndSettle();
      expect(find.text('Kabupaten Sleman'), findsNothing);
      expect(listings.reads, [_id, _id]);
    },
  );

  testWidgets('Public feed and detail contain schedule and area only', (
    tester,
  ) async {
    final auth = FakeAuthService(_viewer);
    addTearDown(auth.dispose);
    final past = WorkPartyListing(
      id: _otherId,
      scheduledAt: DateTime.now().subtract(const Duration(days: 1)),
      timeZone: WorkPartyTimeZone.wib,
      area: WorkPartyArea.bantul,
    );
    final listings = _Listings()
      ..upcoming = [past, _listing]
      ..onGet = (_) async => throw StateError('server unavailable');
    await tester.pumpWidget(MyApp(auth: auth, listings: listings));
    await tester.pumpAndSettle();
    expect(find.text('Kabupaten Bantul'), findsNothing);
    await _tap(tester, find.text('Kabupaten Sleman'));
    expect(find.text('Aksi terbuka tidak dapat dimuat.'), findsOneWidget);
    expect(find.text('Aksi terbuka tidak tersedia.'), findsNothing);
    listings.onGet = (_) async => _listing;
    await _tap(tester, find.text('Segarkan aksi'));
    expect(find.text('Kabupaten Sleman'), findsOneWidget);
    expect(
      find.text(_action.timeZone.formatSchedule(_action.scheduledAt)),
      findsOneWidget,
    );
    for (final privateText in [
      'Titik temu',
      'Deskripsi',
      'Kuota',
      'owner_report',
      'Gabung',
    ]) {
      expect(find.textContaining(privateText), findsNothing);
    }
    await _tap(tester, find.byTooltip('Tutup aksi terbuka'));
    expect(find.text('Kerja bakti terbuka'), findsOneWidget);
  });

  testWidgets('Changing listing ID ignores the old in-flight read', (
    tester,
  ) async {
    final auth = FakeAuthService(_viewer);
    addTearDown(auth.dispose);
    final pending = Completer<WorkPartyListing?>();
    final listings = _Listings()
      ..onGet = (id) => id == _id ? pending.future : Future.value();
    await tester.pumpWidget(
      MyApp(auth: auth, listings: listings, initialListingId: _id),
    );
    await tester.pump();
    expect(listings.reads, [_id]);

    await tester.pumpWidget(
      MyApp(auth: auth, listings: listings, initialListingId: _otherId),
    );
    await tester.pumpAndSettle();
    pending.complete(_listing);
    await tester.pumpAndSettle();
    expect(listings.reads, [_id, _otherId]);
    expect(find.text('Aksi terbuka tidak tersedia.'), findsOneWidget);
    expect(find.text('Kabupaten Sleman'), findsNothing);
  });

  for (final detail in [false, true]) {
    testWidgets(
      '${detail ? 'Detail' : 'Feed'} ignores duplicate refresh before rebuild',
      (tester) async {
        final listings = _Listings();
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: detail
                  ? WorkPartyListingDetail(repository: listings, id: _id)
                  : WorkPartyFeed(repository: listings, onOpen: (_) {}),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final pending = Completer<WorkPartyListing>();
        listings.onGet = (_) => pending.future;
        listings.onList = () async => [await pending.future];

        final button = find.widgetWithText(OutlinedButton, 'Segarkan aksi');
        final refresh = tester.widget<OutlinedButton>(button).onPressed!;
        refresh();
        refresh();
        expect(detail ? listings.reads.length : listings.feedReads, 2);
        await tester.pump();
        expect(tester.widget<OutlinedButton>(button).onPressed, isNull);

        pending.complete(_listing);
        await tester.pumpAndSettle();
        expect(find.text('Kabupaten Sleman'), findsOneWidget);
        expect(tester.widget<OutlinedButton>(button).onPressed, isNotNull);
        await tester.pumpWidget(const SizedBox());
        refresh();
        expect(detail ? listings.reads.length : listings.feedReads, 2);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('Uncertain publish preserves confirmed area and ID across tabs', (
    tester,
  ) async {
    final auth = FakeAuthService(_owner);
    addTearDown(auth.dispose);
    final reports = FakeReportRepository()
      ..onList = ((_, _) async => ReportPage([_report]))
      ..onGet = ((_, _) async => _report)
      ..onPhoto = ((_, _) async => throw StateError('missing photo'));
    final listings = _Listings()
      ..onPublish = (_) async => throw StateError('lost ack');
    await tester.pumpWidget(
      MyApp(
        auth: auth,
        reports: fakeReportServices(repository: reports),
        listings: listings,
      ),
    );
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Aksi Saya'));
    await _tap(tester, find.text('Plastik'));
    await _tap(tester, find.text('Bagikan aksi'));
    await _tap(tester, find.byType(DropdownButton<WorkPartyArea>));
    await _tap(tester, find.text('Kabupaten Sleman').last);
    await _tap(tester, find.text('Tinjau berbagi'));
    expect(find.textContaining('akun yang masuk'), findsOneWidget);
    final schedule = _action.timeZone.formatSchedule(_action.scheduledAt);
    expect(find.textContaining('$schedule\nKabupaten Sleman'), findsOneWidget);
    expect(listings.candidates, isEmpty);
    await _tap(tester, find.text('Konfirmasi bagikan'));
    expect(find.text('Coba bagikan ulang'), findsOneWidget);
    expect(find.text('Salin tautan'), findsNothing);

    listings.onPublish = (_) async => throw const WorkPartySharingRejection();
    await _tap(tester, find.text('Coba bagikan ulang'));
    expect(find.text('Bagikan aksi'), findsNothing);
    await _tap(tester, find.text('Profil'));
    await _tap(tester, find.text('Aksi Saya'));
    await _tap(tester, find.text('Plastik'));
    listings.onPublish = (_) async => WorkPartyPublication(_id, _listing);
    await _tap(tester, find.text('Coba bagikan ulang'));
    expect(listings.candidates, [_candidate, _candidate, _candidate]);
    expect(find.text('Tarik aksi'), findsOneWidget);
  });

  for (final wasPublished in [false, true]) {
    testWidgets(
      'Expired pending publication reconciles ${wasPublished ? 'existing listing' : 'confirmed absence'}',
      (tester) async {
        final listings = _Listings();
        listings.onPublish = (_) async => throw StateError('lost ack');
        var now = _action.scheduledAt.subtract(const Duration(seconds: 1));
        final state = ReportSharingState(
          listings,
          _owner.uid,
          _report.id,
          now: () => now,
        );
        addTearDown(state.dispose);
        final detail = MaterialApp(
          home: Scaffold(
            body: ReportSharingSection(state: state, action: _action),
          ),
        );
        await tester.pumpWidget(detail);
        await tester.pumpAndSettle();
        await _tap(tester, find.text('Bagikan aksi'));
        await _tap(tester, find.byType(DropdownButton<WorkPartyArea>));
        await _tap(tester, find.text('Kabupaten Sleman').last);
        await _tap(tester, find.text('Tinjau berbagi'));
        await _tap(tester, find.text('Konfirmasi bagikan'));
        final retry = tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Coba bagikan ulang'),
            )
            .onPressed!;

        now = _action.scheduledAt;
        listings.onCheck = () async => throw StateError('server unavailable');
        await _tap(tester, find.text('Periksa berbagi di server'));
        expect(state.candidate, _candidate);
        expect(
          find.text('Status berbagi tidak dapat dikonfirmasi.'),
          findsOneWidget,
        );
        expect(find.text('Coba bagikan ulang'), findsNothing);

        listings.onCheck = () async =>
            wasPublished ? WorkPartyPublication(_id, _listing) : null;
        if (wasPublished) {
          // A callback from before expiry checks the server without writing.
          retry();
          await tester.pumpAndSettle();
        } else {
          await _tap(tester, find.text('Periksa berbagi di server'));
        }
        expect(listings.candidates, [_candidate]);
        expect(state.candidate, wasPublished ? isNull : _candidate);
        expect(find.text('Coba bagikan ulang'), findsNothing);
        expect(find.text('Bagikan aksi'), findsNothing);
        if (wasPublished) {
          expect(
            find.text('Aksi terbuka dibagikan: Kabupaten Sleman'),
            findsOneWidget,
          );
          final withdrawn = <String>[];
          listings.onWithdraw = (id) async => withdrawn.add(id);
          await _tap(tester, find.text('Tarik aksi'));
          await _tap(tester, find.text('Konfirmasi tarik'));
          expect(withdrawn, [_id]);
        } else {
          expect(
            find.text(
              'Menurut jam perangkat, jadwal kerja bakti sudah lewat. '
              'Jika jam perangkat salah, sesuaikan lalu periksa lagi di server.',
            ),
            findsOneWidget,
          );
          expect(find.text('Periksa berbagi di server'), findsOneWidget);
          retry();
          await tester.pumpAndSettle();
          expect(listings.candidates, [_candidate]);

          now = _action.scheduledAt.subtract(const Duration(seconds: 1));
          await _tap(tester, find.text('Periksa berbagi di server'));
          expect(find.text('Coba bagikan ulang'), findsOneWidget);

          // Reopening detail under the same shell keeps the original retry.
          await tester.pumpWidget(const SizedBox());
          await tester.pumpWidget(detail);
          await tester.pumpAndSettle();
          expect(find.text('Coba bagikan ulang'), findsOneWidget);
          expect(find.textContaining('Menurut jam perangkat'), findsNothing);
          listings.onPublish = (_) async => WorkPartyPublication(_id, _listing);
          await _tap(tester, find.text('Coba bagikan ulang'));
          expect(listings.candidates, [_candidate, _candidate]);
        }
      },
    );
  }

  testWidgets('Unconfirmed withdrawal hides actions until server settles', (
    tester,
  ) async {
    final auth = FakeAuthService(_owner);
    addTearDown(auth.dispose);
    final reports = FakeReportRepository()
      ..onList = ((_, _) async => ReportPage([_report]))
      ..onGet = ((_, _) async => _report)
      ..onPhoto = ((_, _) async => throw StateError('missing photo'));
    final listings = _Listings();
    listings.onCheck = () async => WorkPartyPublication(_id, _listing);
    listings.onWithdraw = (id) async {
      expect(id, _id);
      throw StateError('pending');
    };
    await tester.pumpWidget(
      MyApp(
        auth: auth,
        reports: fakeReportServices(repository: reports),
        listings: listings,
      ),
    );
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Aksi Saya'));
    await _tap(tester, find.text('Plastik'));
    await _tap(tester, find.text('Tarik aksi'));
    await _tap(tester, find.text('Konfirmasi tarik'));
    expect(find.text('Penarikan belum dikonfirmasi server.'), findsOneWidget);
    expect(find.text('Coba tarik ulang'), findsOneWidget);
    expect(find.text('Bagikan aksi'), findsNothing);
    listings.onCheck = () async => const WorkPartyPublication(_id, null);
    await _tap(tester, find.text('Periksa berbagi di server'));
    expect(
      find.text('Aksi terbuka telah ditarik dan tidak dapat dibagikan lagi.'),
      findsOneWidget,
    );
    expect(find.text('Coba tarik ulang'), findsNothing);
  });
}

const WorkPartyListingCandidate _candidate = (
  id: _id,
  area: WorkPartyArea.sleman,
);
