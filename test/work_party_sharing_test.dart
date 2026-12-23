import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:reresik/main.dart';
import 'package:reresik/src/home/home_screen.dart';
import 'package:reresik/src/report/my_reports_screen.dart';
import 'package:reresik/src/auth/auth_service.dart';
import 'package:reresik/src/report/report.dart';
import 'package:reresik/src/report/work_party_action.dart';
import 'package:reresik/src/sharing/report_sharing_section.dart';
import 'package:reresik/src/sharing/work_party_enrollment.dart';
import 'package:reresik/src/sharing/work_party_feed.dart';
import 'package:reresik/src/sharing/work_party_invitation.dart';
import 'package:reresik/src/sharing/work_party_listing.dart';
import 'package:reresik/src/sharing/work_party_link.dart';
import 'package:reresik/src/ui/components.dart';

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

class _Enrollments implements WorkPartyEnrollmentRepository {
  WorkPartyEnrollment? enrollment;
  final receipts = <String, WorkPartyRegistration>{};
  final joins = <(String, String)>[];
  final activations = <(String, String, String)>[];
  final points = <String>[];
  final pages = <(String, WorkPartyRegistrationCursor?)>[];
  Future<WorkPartyEnrollment?> Function(String)? onGetEnrollment;
  Future<WorkPartyRegistration> Function(String, String)? onJoin;
  Future<WorkPartyRegistration?> Function(String)? onGetRegistration;
  Future<String> Function()? onPoint;
  WorkPartyRegistrationPage Function(String, WorkPartyRegistrationCursor?)?
  onList;

  @override
  Future<WorkPartyEnrollment?> getEnrollment(String id) async =>
      onGetEnrollment == null ? enrollment : onGetEnrollment!(id);

  @override
  Future<WorkPartyRegistration?> getRegistration(String uid, String id) async =>
      onGetRegistration == null ? receipts[uid] : onGetRegistration!(uid);

  @override
  Future<String> getMeetingPoint(String id) async {
    points.add(id);
    return await onPoint?.call() ?? _action.meetingPoint;
  }

  @override
  Future<WorkPartyRegistrationPage> listOwnRegistrations(
    String uid, {
    WorkPartyRegistrationCursor? after,
  }) async {
    pages.add((uid, after));
    return onList?.call(uid, after) ??
        WorkPartyRegistrationPage([?receipts[uid]]);
  }

  @override
  Future<WorkPartyEnrollment> activate(
    String uid,
    String reportId,
    String id,
  ) async {
    activations.add((uid, reportId, id));
    return enrollment = WorkPartyEnrollment(_action.volunteerQuota, 0);
  }

  @override
  Future<WorkPartyRegistration> join(String uid, String id) {
    joins.add((uid, id));
    return onJoin!(uid, id);
  }
}

class _RegistrationCursor implements WorkPartyRegistrationCursor {}

class _Invitations extends _Listings implements WorkPartyInvitationRepository {
  final privateReads = <String>[];
  final inboxReads = <String>[];
  WorkPartyListing? active = _listing;

  @override
  Future<WorkPartyListing?> getPrivate(String id) async {
    privateReads.add(id);
    return active;
  }

  @override
  Future<bool> hasOwnInvitation(String uid, String id) async =>
      uid == _viewer.uid && id == _id;

  @override
  Future<WorkPartyInvitationPage> listOwnInvitations(
    String uid, {
    WorkPartyInvitationCursor? after,
  }) async {
    inboxReads.add(uid);
    return WorkPartyInvitationPage([
      if (uid == _viewer.uid) WorkPartyInvitation(_listing, DateTime.now()),
    ]);
  }

  @override
  Future<WorkPartyPublication> publishPrivate(
    String uid,
    String reportId,
    WorkPartyListingCandidate candidate,
  ) async => WorkPartyPublication(_id, _listing, invitationOnly: true);

  @override
  Future<void> sendInvitation(
    String uid,
    String reportId,
    String id,
    String code,
  ) async {}
}

class _PrivateEnrollments extends _Enrollments
    implements WorkPartyPrivateEnrollmentRepository {
  final privateJoins = <(String, String)>[];

  @override
  Future<WorkPartyEnrollment?> getPrivateEnrollment(String id) async =>
      enrollment;

  @override
  Future<WorkPartyRegistration> joinPrivate(String uid, String id) async {
    privateJoins.add((uid, id));
    return receipts[uid] = WorkPartyRegistration(_listing, DateTime.now());
  }
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'Inbox uses explicit private join, while public URL hides private receipt',
    (tester) async {
      final auth = FakeAuthService(_viewer);
      addTearDown(auth.dispose);
      final listings = _Invitations();
      final enrollments = _PrivateEnrollments()
        ..enrollment = const WorkPartyEnrollment(1, 0);
      await tester.pumpWidget(
        MyApp(auth: auth, listings: listings, enrollments: enrollments),
      );
      await tester.pumpAndSettle();
      await _tap(tester, find.text('Aksi Saya'));
      await _tap(tester, find.text('Undangan'));
      expect(listings.inboxReads, [_viewer.uid]);
      expect(listings.privateReads, isEmpty);
      await _tap(tester, find.text(_listing.area.label));
      expect(listings.privateReads, [_id]);
      expect(enrollments.privateJoins, isEmpty);
      expect(enrollments.points, isEmpty);
      await _tap(tester, find.text('Gabung'));
      expect(enrollments.privateJoins, [(_viewer.uid, _id)]);
      expect(enrollments.joins, isEmpty);
      expect(find.text('Titik temu\n${_action.meetingPoint}'), findsOneWidget);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: WorkPartyListingDetail(
              repository: listings,
              enrollments: enrollments,
              uid: _viewer.uid,
              id: _id,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Aksi terbuka tidak tersedia.'), findsOneWidget);
      expect(find.textContaining('Titik temu\n'), findsNothing);
      expect(enrollments.points, [_id]);
    },
  );

  testWidgets(
    'Aksi Saya keeps reports default and offers joined work parties',
    (tester) async {
      final auth = FakeAuthService(_viewer);
      addTearDown(auth.dispose);
      await tester.pumpWidget(MyApp(auth: auth));
      await tester.pumpAndSettle();
      await _tap(tester, find.text('Aksi Saya'));
      expect(find.byType(MyReportsScreen), findsOneWidget);
      expect(find.text('Laporan'), findsOneWidget);
      expect(find.text('Diikuti'), findsOneWidget);
    },
  );

  testWidgets('Owner must review activation before sharing quota or point', (
    tester,
  ) async {
    final auth = FakeAuthService(_owner);
    addTearDown(auth.dispose);
    final reports = FakeReportRepository()
      ..onList = ((_, _) async => ReportPage([_report]))
      ..onGet = ((_, _) async => _report)
      ..onPhoto = ((_, _) async => throw StateError('missing photo'));
    final listings = _Listings()
      ..onCheck = () async => WorkPartyPublication(_id, _listing);
    final enrollments = _Enrollments();
    await tester.pumpWidget(
      MyApp(
        auth: auth,
        reports: fakeReportServices(repository: reports),
        listings: listings,
        enrollments: enrollments,
      ),
    );
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Aksi Saya'));
    await _tap(tester, find.text('Plastik'));
    expect(enrollments.activations, isEmpty);
    await _tap(tester, find.text('Buka pendaftaran'));
    expect(enrollments.activations, isEmpty);
    expect(
      find.textContaining('Hanya peserta terdaftar dapat melihat titik temu.'),
      findsOneWidget,
    );
    await _tap(tester, find.text('Konfirmasi buka pendaftaran'));
    expect(enrollments.activations, [(_owner.uid, _report.id, _id)]);
    expect(enrollments.points, isEmpty);
    expect(listings.candidates, isEmpty);
    expect(find.text('Pendaftaran dibuka · Relawan: 0 / 37'), findsOneWidget);
  });

  testWidgets(
    'Link, login, legacy listing and refresh never join; lost reply is checked',
    (tester) async {
      final auth = FakeAuthService();
      addTearDown(auth.dispose);
      final reports = FakeReportRepository();
      final listings = _Listings()..onGet = (_) async => _listing;
      final enrollments = _Enrollments();
      final reply = Completer<WorkPartyRegistration>();
      enrollments.onJoin = (_, _) => reply.future;
      await tester.pumpWidget(
        MyApp(
          auth: auth,
          reports: fakeReportServices(repository: reports),
          listings: listings,
          enrollments: enrollments,
          initialListingId: _id,
        ),
      );
      await tester.pumpAndSettle();
      expect(listings.reads, isEmpty);
      auth.setUser(_viewer);
      await tester.pumpAndSettle();
      expect(find.text('Pendaftaran belum dibuka.'), findsOneWidget);
      expect(find.text('Gabung'), findsNothing);
      enrollments.enrollment = const WorkPartyEnrollment(2, 0);
      await _tap(tester, find.text('Segarkan aksi'));
      expect(find.text('Relawan\n0 / 2'), findsOneWidget);
      expect(enrollments.joins, isEmpty);
      expect(enrollments.points, isEmpty);
      await tester.tap(find.text('Gabung'));
      await tester.tap(find.text('Gabung'));
      await tester.pump();
      expect(enrollments.joins, [(_viewer.uid, _id)]);
      expect(find.text('Sudah bergabung'), findsNothing);
      reply.completeError(WorkPartyEnrollmentFailure.unconfirmed);
      await tester.pumpAndSettle();
      expect(find.text('Coba gabung lagi'), findsOneWidget);
      expect(find.text('Sudah bergabung'), findsNothing);
      expect(enrollments.points, isEmpty);
      enrollments.receipts[_viewer.uid] = WorkPartyRegistration(
        _listing,
        DateTime.now(),
      );
      enrollments.enrollment = const WorkPartyEnrollment(2, 1);
      await _tap(tester, find.text('Periksa pendaftaran di server'));
      expect(enrollments.joins, [(_viewer.uid, _id)]);
      expect(find.text('Sudah bergabung'), findsOneWidget);
      expect(find.text('Titik temu\nTitik temu privat'), findsOneWidget);
      expect(find.text('Relawan\n1 / 2'), findsOneWidget);
      expect(reports.listCalls, isEmpty);
      expect(reports.detailCalls, isEmpty);
      expect(reports.photoCalls, isEmpty);
    },
  );

  testWidgets('Full and withdrawn joins recover on server refresh', (
    tester,
  ) async {
    final auth = FakeAuthService(_viewer);
    addTearDown(auth.dispose);
    final listings = _Listings()..onGet = (_) async => _listing;
    final enrollments = _Enrollments()
      ..enrollment = const WorkPartyEnrollment(2, 1)
      ..onJoin = ((_, _) async => throw WorkPartyEnrollmentFailure.full);
    await tester.pumpWidget(
      MyApp(
        auth: auth,
        listings: listings,
        enrollments: enrollments,
        initialListingId: _id,
      ),
    );
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Gabung'));
    expect(find.text('Kuota relawan penuh.'), findsOneWidget);
    expect(find.text('Relawan\n2 / 2'), findsOneWidget);
    expect(find.text('Gabung'), findsNothing);
    expect(enrollments.points, isEmpty);
    await _tap(tester, find.text('Segarkan aksi'));
    enrollments.onJoin = (_, _) async {
      listings.onGet = (_) async => null;
      throw WorkPartyEnrollmentFailure.unavailable;
    };
    await _tap(tester, find.text('Gabung'));
    expect(find.text('Pendaftaran sudah tidak tersedia.'), findsOneWidget);
    expect(find.textContaining('Relawan\n'), findsNothing);
    await _tap(tester, find.text('Segarkan aksi'));
    expect(find.text('Aksi terbuka tidak tersedia.'), findsOneWidget);
    expect(enrollments.joins, [(_viewer.uid, _id), (_viewer.uid, _id)]);
  });

  testWidgets(
    'Confirmed M9 summary stays visible while registration is pending',
    (tester) async {
      final auth = FakeAuthService(_viewer);
      addTearDown(auth.dispose);
      final registration = Completer<WorkPartyRegistration?>();
      final enrollments = _Enrollments()
        ..enrollment = const WorkPartyEnrollment(2, 0)
        ..onGetRegistration = (_) => registration.future;
      final listings = _Listings()..onGet = (_) async => _listing;
      await tester.pumpWidget(
        MyApp(
          auth: auth,
          listings: listings,
          enrollments: enrollments,
          initialListingId: _id,
        ),
      );
      await tester.pump();
      await tester.pump();

      expect(find.text(_listing.schedule), findsOneWidget);
      expect(find.text('Gabung'), findsNothing);
      expect(find.text('Pendaftaran belum dibuka.'), findsNothing);
      final refresh = find.widgetWithText(OutlinedButton, 'Segarkan aksi');
      expect(tester.widget<OutlinedButton>(refresh).onPressed, isNull);
      expect(listings.reads, [_id]);

      registration.complete(null);
      await tester.pumpAndSettle();
      expect(find.text(_listing.schedule), findsOneWidget);
      expect(find.text('Relawan\n0 / 2'), findsOneWidget);
      expect(find.text('Gabung'), findsOneWidget);
      expect(tester.widget<OutlinedButton>(refresh).onPressed, isNotNull);
      expect(enrollments.joins, isEmpty);
    },
  );

  testWidgets(
    'Confirmed member schedule stays visible while point is pending',
    (tester) async {
      final auth = FakeAuthService(_viewer);
      addTearDown(auth.dispose);
      final point = Completer<String>();
      final enrollments = _Enrollments()..onPoint = () => point.future;
      enrollments.receipts[_viewer.uid] = WorkPartyRegistration(
        _listing,
        DateTime.now(),
      );
      await tester.pumpWidget(
        MyApp(
          auth: auth,
          listings: _Listings()..onGet = (_) async => _listing,
          enrollments: enrollments,
          initialListingId: _id,
        ),
      );
      await tester.pump();
      await tester.pump();

      expect(enrollments.points, [_id]);
      expect(find.text(_listing.schedule), findsOneWidget);
      expect(find.text('Sudah bergabung'), findsOneWidget);
      expect(find.textContaining('Titik temu\n'), findsNothing);
      expect(find.text('Gabung'), findsNothing);

      point.complete('Balai warga');
      await tester.pumpAndSettle();
      expect(find.text('Titik temu\nBalai warga'), findsOneWidget);
      expect(find.text('Gabung'), findsNothing);
    },
  );

  testWidgets('Public summary expires while enrollment read is pending', (
    tester,
  ) async {
    final auth = FakeAuthService(_viewer);
    addTearDown(auth.dispose);
    final listing = WorkPartyListing(
      id: _id,
      scheduledAt: DateTime.now().add(const Duration(seconds: 10)),
      timeZone: _listing.timeZone,
      area: _listing.area,
    );
    final enrollment = Completer<WorkPartyEnrollment?>();
    final reads = <String>[];
    final enrollments = _Enrollments()
      ..onGetEnrollment = (id) {
        reads.add(id);
        return enrollment.future;
      };
    await tester.pumpWidget(
      MyApp(
        auth: auth,
        listings: _Listings()..onGet = (_) async => listing,
        enrollments: enrollments,
        initialListingId: _id,
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(reads, [_id]);
    expect(find.text(listing.schedule), findsOneWidget);
    expect(find.text('Gabung'), findsNothing);
    await tester.pump(const Duration(seconds: 11));
    expect(find.text(listing.schedule), findsNothing);

    enrollment.complete(const WorkPartyEnrollment(2, 0));
    await tester.pumpAndSettle();
    expect(find.text(listing.schedule), findsNothing);
    expect(find.text('Aksi terbuka tidak tersedia.'), findsOneWidget);
    expect(find.text('Gabung'), findsNothing);
  });

  testWidgets(
    'M9 summary survives failed registration read and keeps join closed',
    (tester) async {
      final auth = FakeAuthService(_viewer);
      addTearDown(auth.dispose);
      final enrollments = _Enrollments()
        ..onGetRegistration = ((_) async =>
            throw WorkPartyEnrollmentFailure.unconfirmed)
        ..enrollment = const WorkPartyEnrollment(2, 0);
      await tester.pumpWidget(
        MyApp(
          auth: auth,
          listings: _Listings()..onGet = (_) async => _listing,
          enrollments: enrollments,
          initialListingId: _id,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(_listing.schedule), findsOneWidget);
      expect(
        find.text('Pendaftaran belum dapat diperiksa di server.'),
        findsOneWidget,
      );
      expect(find.text('Gabung'), findsNothing);
      expect(enrollments.points, isEmpty);
      enrollments.onGetRegistration = null;
      await _tap(tester, find.text('Segarkan aksi'));
      expect(find.text('Gabung'), findsOneWidget);
      expect(enrollments.joins, isEmpty);
    },
  );

  testWidgets(
    'Withdrawn receipt remains in Aksi Diikuti; late point stays with old UID',
    (tester) async {
      final auth = FakeAuthService(_viewer);
      addTearDown(auth.dispose);
      final reports = FakeReportRepository();
      final listings = _Listings()..onGet = (_) async => null;
      final cursor = _RegistrationCursor();
      final point = Completer<String>();
      final receipt = WorkPartyRegistration(_listing, DateTime.now());
      final enrollments = _Enrollments()
        ..onList = (uid, after) => WorkPartyRegistrationPage([
          if (uid == _viewer.uid && after == null) receipt,
        ], next: uid == _viewer.uid && after == null ? cursor : null);
      await tester.pumpWidget(
        MyApp(
          auth: auth,
          reports: fakeReportServices(repository: reports),
          listings: listings,
          enrollments: enrollments,
        ),
      );
      await tester.pumpAndSettle();
      await _tap(tester, find.text('Aksi Saya'));
      expect(enrollments.pages, isEmpty);
      expect(reports.listCalls, [(uid: _viewer.uid, after: null)]);
      await _tap(tester, find.text('Diikuti'));
      await _tap(tester, find.text('Muat lebih banyak'));
      expect(enrollments.pages, [(_viewer.uid, null), (_viewer.uid, cursor)]);
      expect(enrollments.points, isEmpty);
      await _tap(tester, find.text(_listing.area.label));
      expect(find.text('Titik temu\nTitik temu privat'), findsOneWidget);
      await _tap(tester, find.text('Kembali ke daftar aksi'));
      enrollments.onPoint = () => point.future;
      await tester.tap(find.text(_listing.area.label));
      await tester.pump();
      expect(enrollments.points, [_id, _id]);
      expect(find.text(_listing.schedule), findsOneWidget);
      auth.setUser(_owner);
      await tester.pumpAndSettle();
      point.complete('Titik temu akun lama');
      await tester.pumpAndSettle();
      expect(find.textContaining('Titik temu akun lama'), findsNothing);
      await _tap(tester, find.text('Aksi Saya'));
      await _tap(tester, find.text('Diikuti'));
      expect(find.text('Belum ikut aksi'), findsOneWidget);
      expect(enrollments.pages.last, (_owner.uid, null));
      expect(listings.reads, isEmpty);
      expect(reports.detailCalls, isEmpty);
      expect(reports.photoCalls, isEmpty);
    },
  );

  testWidgets(
    'Late join result after account change cannot fetch meeting point',
    (tester) async {
      final auth = FakeAuthService(_viewer);
      addTearDown(auth.dispose);
      final reply = Completer<WorkPartyRegistration>();
      final listings = _Listings()..onGet = (_) async => _listing;
      final enrollments = _Enrollments()
        ..enrollment = const WorkPartyEnrollment(2, 0)
        ..onJoin = (_, _) => reply.future;
      await tester.pumpWidget(
        MyApp(
          auth: auth,
          listings: listings,
          enrollments: enrollments,
          initialListingId: _id,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Gabung'));
      await tester.pump();
      auth.setUser(_owner);
      await tester.pumpAndSettle();
      reply.complete(WorkPartyRegistration(_listing, DateTime.now()));
      await tester.pumpAndSettle();
      expect(enrollments.joins, [(_viewer.uid, _id)]);
      expect(enrollments.points, isEmpty);
      expect(find.text('Sudah bergabung'), findsNothing);
      expect(find.text('Gabung'), findsOneWidget);
    },
  );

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
    expect(find.byKey(const ValueKey('page-home')), findsOneWidget);
    expect(find.text('Kabupaten Sleman'), findsOneWidget);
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
                  : HomeScreen(
                      listings: listings,
                      onOpenListing: (_) {},
                      onOpenCampaign: (_) {},
                    ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final pending = Completer<WorkPartyListing>();
        listings.onGet = (_) => pending.future;
        listings.onList = () async => [await pending.future];

        VoidCallback? onPressed() => detail
            ? tester
                  .widget<OutlinedButton>(
                    find.widgetWithText(OutlinedButton, 'Segarkan aksi'),
                  )
                  .onPressed
            : tester
                  .widget<IconButton>(
                    find.widgetWithIcon(IconButton, Icons.refresh),
                  )
                  .onPressed;
        final refresh = onPressed()!;
        refresh();
        refresh();
        expect(detail ? listings.reads.length : listings.feedReads, 2);
        await tester.pump();
        expect(onPressed(), isNull);

        pending.complete(_listing);
        await tester.pumpAndSettle();
        expect(find.text('Kabupaten Sleman'), findsOneWidget);
        expect(onPressed(), isNotNull);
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

  testWidgets('Owner can withdraw sharing while proof is awaiting review', (
    tester,
  ) async {
    final auth = FakeAuthService(_owner);
    addTearDown(auth.dispose);
    // Simulate a device clock behind the server, so schedule alone is insufficient.
    final report = SavedReport(
      id: _report.id,
      category: _report.category,
      volume: _report.volume,
      status: awaitingVerificationStatus,
      description: _report.description,
      location: _report.location,
      capturedAt: _report.capturedAt,
      createdAt: _report.createdAt,
      photoPath: _report.photoPath,
      action: _action,
      cleanupEvidence: CleanupEvidence(
        photoPath: cleanupEvidencePhotoPath(_owner.uid, _report.id, _id),
        capturedAt: _action.scheduledAt,
        submittedAt: _action.scheduledAt,
        distanceMeters: 50,
        accuracyMeters: 10,
      ),
    );
    final reports = FakeReportRepository()
      ..onList = ((_, _) async => ReportPage([report]))
      ..onGet = ((_, _) async => report)
      ..onPhoto = ((_, _) async => throw StateError('missing photo'));
    final withdrawals = <String>[];
    final listings = _Listings();
    listings.onCheck = () async => WorkPartyPublication(_id, _listing);
    listings.onWithdraw = (id) async => withdrawals.add(id);
    await tester.pumpWidget(
      MyApp(
        auth: auth,
        reports: fakeReportServices(repository: reports),
        listings: listings,
        enrollments: _Enrollments(),
      ),
    );
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Aksi Saya'));
    await _tap(tester, find.text('Plastik'));
    expect(
      find.widgetWithText(StatusChip, 'Menunggu Verifikasi'),
      findsOneWidget,
    );
    expect(find.text('Lokasi sesuai (≤50 m).'), findsOneWidget);
    expect(find.text('Buka pendaftaran'), findsNothing);
    expect(find.text('Ambil bukti pembersihan'), findsNothing);
    await _tap(tester, find.text('Tarik aksi'));
    await _tap(tester, find.text('Konfirmasi tarik'));
    expect(withdrawals, [_id]);
    expect(
      find.widgetWithText(StatusChip, 'Menunggu Verifikasi'),
      findsOneWidget,
    );
  });
}

const WorkPartyListingCandidate _candidate = (
  id: _id,
  area: WorkPartyArea.sleman,
);
