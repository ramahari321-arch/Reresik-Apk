import 'dart:async';
import 'dart:typed_data';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:reresik/main.dart';
import 'package:reresik/src/auth/auth_service.dart';
import 'package:reresik/src/report/cleanup_review.dart';
import 'package:reresik/src/report/fundraising_action.dart';
import 'package:reresik/src/report/report.dart';
import 'package:reresik/src/report/report_photo_client.dart';
import 'package:reresik/src/report/work_party_action.dart';

import 'support/fake_auth_service.dart';
import 'support/fake_report_services.dart';

class _AdminAuth extends FakeAuthService implements AdminAuth {
  _AdminAuth()
    : super(const ReresikUser(uid: 'admin', email: 'admin@example.test'));

  final tokens = StreamController<String?>();
  var refreshed = Completer<bool>();
  Future<bool>? lookup;
  bool allowed = true;
  String? uid = 'admin';

  @override
  String? get currentUid => uid;

  @override
  Stream<String?> get tokenUsers => tokens.stream;

  @override
  Future<bool> hasAdminClaim(String uid, {bool refresh = false}) async =>
      refresh ? refreshed.future : lookup ?? Future.value(allowed);

  void switchTo(String? uid) {
    this.uid = uid;
    setUser(
      uid == null ? null : ReresikUser(uid: uid, email: '$uid@example.test'),
    );
    tokens.add(uid);
  }
}

class _Reviews extends FakeReportRepository implements CleanupReviewRepository {
  final queue = Completer<({List<PendingCleanup> items, ReportCursor? next})>();
  final decision = Completer<bool>();
  final intents = <CleanupReviewIntent>[];
  PendingCleanup? detail;
  bool denyDetail = false;
  bool denyPhoto = false;
  int queueReads = 0;

  @override
  Future<Uint8List> loadReviewPhoto(
    String adminUid,
    PendingCleanup item, {
    required bool after,
    required bool Function() isCurrent,
  }) async {
    expect(adminUid, 'admin');
    expect(isCurrent(), isTrue);
    if (denyPhoto) {
      throw const ReportPhotoAccessDenied();
    }
    return Uint8List(0);
  }

  @override
  Future<({List<PendingCleanup> items, ReportCursor? next})>
  listPendingCleanup({ReportCursor? after}) {
    queueReads++;
    return queue.future;
  }

  @override
  Future<PendingCleanup?> getPendingCleanup(String reportId) async {
    if (denyDetail) {
      throw FirebaseException(
        plugin: 'cloud_firestore',
        code: 'permission-denied',
      );
    }
    return detail;
  }

  @override
  Future<bool> decideCleanup(
    String adminUid,
    PendingCleanup item,
    CleanupReviewIntent intent, {
    required bool Function() isCurrent,
  }) {
    intents.add(intent);
    return intents.length == 1 ? decision.future : Future.value(true);
  }
}

PendingCleanup _pending({bool fundraising = false}) {
  final now = DateTime.utc(2027);
  return (
    ownerUid: 'owner',
    report: SavedReport(
      id: 'report',
      category: 'Plastik',
      volume: 'Kecil',
      status: awaitingVerificationStatus,
      description: 'Botol',
      location: const ReportLocation(0, 0, 0),
      capturedAt: now,
      createdAt: now,
      photoPath: null,
      fundraisingAction: fundraising
          ? FundraisingAction(
              targetRupiah: 10000,
              costBreakdown: [
                FundraisingCost(description: 'Kantong', amountRupiah: 10000),
              ],
              deadlineAt: now.add(const Duration(days: 7)),
              timeZone: WorkPartyTimeZone.wib,
            )
          : null,
      cleanupEvidence: CleanupEvidence(
        photoPath: 'after.jpg',
        capturedAt: now,
        submittedAt: now,
        distanceMeters: 10,
        accuracyMeters: 5,
      ),
    ),
  );
}

Future<void> _mount(
  WidgetTester tester,
  _AdminAuth auth,
  _Reviews repository,
) async {
  addTearDown(auth.dispose);
  addTearDown(auth.tokens.close);
  // Tall enough to build the whole review page at once.
  tester.view.physicalSize = const Size(800, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MyApp(
      auth: auth,
      reports: ReportServices(
        camera: FakeReportCamera(),
        locator: FakeReportLocator(),
        repository: repository,
      ),
    ),
  );
  await tester.pumpAndSettle();
  auth.tokens.add('admin');
  await tester.pumpAndSettle();
}

Finder _field(String label) => find.byWidgetPredicate(
  (widget) => widget is TextField && widget.decoration?.labelText == label,
);

Finder _login(String label) => find.byKey(ValueKey('auth-$label'));

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pump();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

/// Brings a widget clear of the page edges.
Future<void> _show(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pump();
}

Future<void> _openAdmin(WidgetTester tester) async {
  await _tap(tester, find.text('Profil').last); // The bar, not the title.
  await _tap(tester, find.text('Admin'));
}

Future<void> _startDecision(
  WidgetTester tester,
  _AdminAuth auth,
  _Reviews repository,
) async {
  final item = _pending();
  repository.detail = item;
  repository.queue.complete((items: [item], next: null));
  await _mount(tester, auth, repository);
  auth.refreshed.complete(true);
  await _openAdmin(tester);
  await _tap(tester, find.text('Plastik · Kecil'));
  await tester.ensureVisible(_field('Catatan penolakan'));
  await tester.enterText(_field('Catatan penolakan'), '  Coba ulang foto.  ');
  final reject = find.widgetWithText(OutlinedButton, 'Tolak');
  await tester.ensureVisible(reject);
  await tester.tap(reject);
  await tester.pump();
  expect(repository.intents.single.note, 'Coba ulang foto.');
}

void main() {
  testWidgets(
    'Same UID token refresh hides then restores exact unresolved decision',
    (tester) async {
      final auth = _AdminAuth();
      final repository = _Reviews();
      await _startDecision(tester, auth, repository);

      final recheck = Completer<bool>();
      auth.lookup = recheck.future;
      auth.tokens.add('admin');
      await tester.pump();
      expect(find.textContaining('Coba ulang foto.'), findsNothing);
      repository.decision.completeError(StateError('lost response'));
      recheck.complete(true);
      await tester.pumpAndSettle();
      await _tap(tester, find.text('Coba ulang keputusan'));
      expect(repository.intents, hasLength(2));
      expect(
        identical(repository.intents.first, repository.intents.last),
        isTrue,
      );
    },
  );

  testWidgets('Unconfirmed decision can be left for the queue', (tester) async {
    final auth = _AdminAuth();
    final repository = _Reviews();
    await _startDecision(tester, auth, repository);
    // Locked only while the request is still running.
    expect(find.text('Kembali ke antrean'), findsNothing);
    repository.decision.completeError(StateError('refused'));
    await tester.pumpAndSettle();
    expect(find.text('Coba ulang keputusan'), findsOneWidget);
    final reads = repository.queueReads;
    await _tap(tester, find.text('Kembali ke antrean'));
    expect(find.text('Coba ulang keputusan'), findsNothing);
    expect(find.text('Plastik · Kecil'), findsOneWidget);
    expect(repository.queueReads, reads + 1);
    expect(repository.intents, hasLength(1));
  });

  for (final logout in [false, true]) {
    testWidgets(
      '${logout ? 'Same UID relogin' : 'Confirmed claim loss'} clears unresolved decision',
      (tester) async {
        final auth = _AdminAuth();
        final repository = _Reviews();
        await _startDecision(tester, auth, repository);
        if (logout) {
          auth.switchTo(null);
        } else {
          auth.allowed = false;
          auth.tokens.add('admin');
        }
        await tester.pumpAndSettle();
        repository.decision.completeError(StateError('lost response'));
        auth.allowed = true;
        auth.switchTo('admin');
        await tester.pumpAndSettle();
        await _openAdmin(tester);
        expect(find.text('Coba ulang keputusan'), findsNothing);
        expect(find.text('Plastik · Kecil'), findsOneWidget);
      },
    );
  }

  for (final photo in [false, true]) {
    testWidgets(
      'Stale pending ${photo ? 'photo' : 'report'} denial keeps valid claim and refreshes queue',
      (tester) async {
        final auth = _AdminAuth();
        final item = _pending();
        final repository = _Reviews()
          ..detail = item
          ..denyDetail = !photo
          ..denyPhoto = photo;
        repository.queue.complete((items: [item], next: null));
        await _mount(tester, auth, repository);
        auth.refreshed.complete(true);
        await _openAdmin(tester);
        await _tap(tester, find.text('Plastik · Kecil'));
        expect(find.text('Verifikasi pembersihan'), findsOneWidget);
        expect(repository.queueReads, 2);
      },
    );
  }

  testWidgets(
    'Admin queue labels campaign and approval does not claim disbursement',
    (tester) async {
      final auth = _AdminAuth();
      final item = _pending(fundraising: true);
      final repository = _Reviews()..detail = item;
      repository.queue.complete((items: [item], next: null));
      await _mount(tester, auth, repository);
      auth.refreshed.complete(true);
      await _openAdmin(tester);
      expect(find.textContaining('Kampanye dana simulasi'), findsOneWidget);
      await _tap(tester, find.text('Plastik · Kecil'));
      expect(
        find.textContaining('Persetujuan bukti bukan pencairan dana.'),
        findsOneWidget,
      );
    },
  );

  testWidgets('New UID checks role while previous forced refresh waits', (
    tester,
  ) async {
    final auth = _AdminAuth();
    await _mount(tester, auth, _Reviews());
    await _tap(tester, find.text('Profil'));
    await _show(tester, find.text('Admin'));
    await tester.tap(find.text('Admin'));
    await tester.pump();
    auth.switchTo('second');
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Profil'));
    expect(find.text('Admin'), findsOneWidget);
    auth.refreshed.complete(false);
    await tester.pumpAndSettle();
    expect(find.text('Admin'), findsOneWidget);
  });

  testWidgets('Failed forced claim refresh exposes retry', (tester) async {
    final auth = _AdminAuth();
    final repository = _Reviews();
    repository.queue.complete((items: <PendingCleanup>[], next: null));
    await _mount(tester, auth, repository);
    await _tap(tester, find.text('Profil'));
    await _show(tester, find.text('Admin'));
    await tester.tap(find.text('Admin'));
    auth.refreshed.completeError(StateError('offline'));
    await tester.pumpAndSettle();
    expect(find.text('Admin'), findsNothing);
    expect(find.text('Coba cek akses admin'), findsOneWidget);
    auth.refreshed = Completer<bool>()..complete(true);
    await _tap(tester, find.text('Coba cek akses admin'));
    expect(find.text('Verifikasi pembersihan'), findsOneWidget);
  });
  testWidgets('Admin claim loss drops in-flight queue result for same UID', (
    tester,
  ) async {
    final auth = _AdminAuth();
    final repository = _Reviews();
    addTearDown(auth.dispose);
    addTearDown(auth.tokens.close);
    await tester.pumpWidget(
      MyApp(
        auth: auth,
        reports: ReportServices(
          camera: FakeReportCamera(),
          locator: FakeReportLocator(),
          repository: repository,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Admin'), findsNothing);
    auth.tokens.add('admin');
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Profil'));
    await _show(tester, find.text('Admin'));
    await tester.tap(find.text('Admin'));
    auth.refreshed.complete(true);
    await tester.pump();
    await tester.pump();
    expect(find.text('Verifikasi pembersihan'), findsOneWidget);

    auth.allowed = false;
    auth.tokens.add('admin');
    await tester.pump();
    repository.queue.complete((items: <PendingCleanup>[], next: null));
    await tester.pumpAndSettle();
    expect(find.text('Verifikasi pembersihan'), findsNothing);
    expect(find.text('Admin'), findsNothing);
    expect(find.widgetWithText(AppBar, 'Profil'), findsOneWidget);
  });

  testWidgets('Pengguna tanpa sesi tidak langsung membuka Beranda', (
    tester,
  ) async {
    final auth = FakeAuthService();
    addTearDown(auth.dispose);
    await tester.pumpWidget(MyApp(auth: auth));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('page-home')), findsNothing);
    expect(find.widgetWithText(FilledButton, 'Masuk'), findsOneWidget);
  });

  testWidgets('Daftar, lihat profil, keluar, dan masuk lagi', (tester) async {
    final auth = FakeAuthService();
    addTearDown(auth.dispose);
    await tester.pumpWidget(MyApp(auth: auth));
    await tester.pumpAndSettle();

    await _tap(tester, find.text('Belum punya akun? Daftar'));
    await _tap(tester, find.widgetWithText(FilledButton, 'Daftar'));
    expect(find.text('Isi nama lengkap.'), findsOneWidget);
    expect(auth.registerCalls, 0);

    await tester.enterText(_login('Nama lengkap'), ' Sinta ');
    await tester.enterText(_login('Email'), 'sinta@example.test');
    await tester.enterText(_login('Kata sandi'), 'TestPass123');
    await tester.enterText(_login('Ulangi kata sandi'), 'TestPass124');
    await _tap(tester, find.widgetWithText(FilledButton, 'Daftar'));
    expect(find.text('Kata sandi belum sama.'), findsOneWidget);
    expect(auth.registerCalls, 0);
    await tester.enterText(_login('Ulangi kata sandi'), 'TestPass123');
    await _tap(tester, find.widgetWithText(FilledButton, 'Daftar'));
    expect(find.byKey(const ValueKey('page-home')), findsOneWidget);

    await _tap(tester, find.text('Profil'));
    expect(find.text('Sinta'), findsOneWidget);
    expect(find.text('sinta@example.test'), findsOneWidget);
    await _tap(tester, find.text('Keluar'));
    expect(find.widgetWithText(FilledButton, 'Masuk'), findsOneWidget);

    await tester.enterText(_login('Email'), 'sinta@example.test');
    await tester.enterText(_login('Kata sandi'), 'wrong-password');
    await _tap(tester, find.widgetWithText(FilledButton, 'Masuk'));
    expect(find.text('Email atau kata sandi salah.'), findsOneWidget);
    expect(find.byKey(const ValueKey('page-home')), findsNothing);

    await tester.enterText(_login('Kata sandi'), 'TestPass123');
    await _tap(tester, find.widgetWithText(FilledButton, 'Masuk'));
    expect(find.byKey(const ValueKey('page-home')), findsOneWidget);
  });

  testWidgets('Peran admin baru muncul saat Profil dibuka', (tester) async {
    final auth = _AdminAuth()..allowed = false;
    final repository = _Reviews();
    await _mount(tester, auth, repository);
    await _tap(tester, find.text('Profil'));
    expect(find.text('Admin'), findsNothing);

    // The server granted the role after this account signed in.
    auth.allowed = true;
    auth.refreshed.complete(true);
    await tester.pumpAndSettle();
    expect(find.text('Admin'), findsOneWidget);
    expect(find.text('Verifikasi pembersihan'), findsNothing);
  });

  testWidgets('Pemeriksaan peran yang gagal tidak mengganggu Profil', (
    tester,
  ) async {
    final auth = _AdminAuth()..allowed = false;
    await _mount(tester, auth, _Reviews());
    await _tap(tester, find.text('Profil'));
    auth.refreshed.completeError(StateError('offline'));
    await tester.pumpAndSettle();
    expect(find.text('Admin'), findsNothing);
    expect(find.text('Coba cek akses admin'), findsNothing);
    expect(find.text('Salin kode akun'), findsOneWidget);
  });

  testWidgets('Nama diubah dari Profil dan sapaan ikut berubah', (
    tester,
  ) async {
    final auth = FakeAuthService(
      const ReresikUser(uid: 'member', email: 'a@example.test', name: 'Sinta'),
    );
    addTearDown(auth.dispose);
    await tester.pumpWidget(MyApp(auth: auth));
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Profil'));
    await _tap(tester, find.text('Ubah nama'));
    final field = find.byKey(const ValueKey('new-name'));
    await tester.enterText(field, '   ');
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();
    expect(find.text('Isi nama.'), findsOneWidget);

    auth.nameError = const AuthFailure('Tidak bisa terhubung. Coba lagi.');
    await tester.enterText(field, ' Sinta Dewi ');
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();
    expect(find.text('Tidak bisa terhubung. Coba lagi.'), findsOneWidget);

    auth.nameError = null;
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();
    expect(field, findsNothing);
    expect(find.text('Sinta Dewi'), findsOneWidget);
    // Still on the same page, not thrown back to Beranda.
    expect(find.text('Ubah nama'), findsOneWidget);
    await _tap(tester, find.text('Beranda'));
    expect(find.text('Sinta Dewi'), findsOneWidget);
  });

  testWidgets('Kata sandi diganti dari Profil setelah yang lama cocok', (
    tester,
  ) async {
    final auth = FakeAuthService(
      const ReresikUser(uid: 'member', email: 'a@example.test', name: 'Sinta'),
    );
    addTearDown(auth.dispose);
    await tester.pumpWidget(MyApp(auth: auth));
    await tester.pumpAndSettle();
    await _tap(tester, find.text('Profil'));
    await _tap(tester, find.text('Ganti kata sandi'));
    Future<void> submit(String current, String next, String repeat) async {
      for (final (key, value) in [
        ('current-password', current),
        ('new-password', next),
        ('repeat-password', repeat),
      ]) {
        await tester.enterText(find.byKey(ValueKey(key)), value);
      }
      await tester.tap(find.text('Simpan'));
      await tester.pumpAndSettle();
    }

    await submit('', 'pendek', 'lain');
    expect(find.text('Isi kata sandi lama.'), findsOneWidget);
    expect(find.text('Gunakan minimal 8 karakter.'), findsOneWidget);
    expect(find.text('Kata sandi belum sama.'), findsOneWidget);

    await submit('kata-sandi-lama', 'kata-sandi-lama', 'kata-sandi-lama');
    expect(find.text('Harus berbeda dari yang lama.'), findsOneWidget);

    await submit('salah-ketik', 'kata-sandi-baru', 'kata-sandi-baru');
    expect(find.text('Kata sandi lama salah.'), findsOneWidget);
    expect(auth.currentPassword, 'kata-sandi-lama');

    auth.passwordError = const AuthFailure('Tidak bisa terhubung. Coba lagi.');
    await submit('kata-sandi-lama', 'kata-sandi-baru', 'kata-sandi-baru');
    expect(find.text('Tidak bisa terhubung. Coba lagi.'), findsOneWidget);

    auth.passwordError = null;
    await submit('kata-sandi-lama', 'kata-sandi-baru', 'kata-sandi-baru');
    expect(auth.currentPassword, 'kata-sandi-baru');
    expect(find.text('Kata sandi sudah diganti.'), findsOneWidget);
    expect(find.byKey(const ValueKey('new-password')), findsNothing);
    expect(find.text('Salin kode akun'), findsOneWidget);
  });

  testWidgets('Lupa kata sandi mengirim tautan tanpa membocorkan akun', (
    tester,
  ) async {
    final auth = FakeAuthService();
    addTearDown(auth.dispose);
    await tester.pumpWidget(MyApp(auth: auth));
    await tester.pumpAndSettle();
    await tester.enterText(_login('Email'), 'sinta@example.test');
    await _tap(tester, find.text('Lupa kata sandi?'));

    final field = find.byKey(const ValueKey('reset-email'));
    expect(
      tester.widget<TextField>(field).controller!.text,
      'sinta@example.test',
    );
    await tester.enterText(field, 'bukan email');
    await tester.tap(find.text('Kirim tautan'));
    await tester.pumpAndSettle();
    expect(find.text('Masukkan email yang valid.'), findsOneWidget);
    expect(auth.resets, isEmpty);

    auth.resetError = const AuthFailure('Tidak bisa terhubung. Coba lagi.');
    await tester.enterText(field, ' sinta@example.test ');
    await tester.tap(find.text('Kirim tautan'));
    await tester.pumpAndSettle();
    expect(find.text('Tidak bisa terhubung. Coba lagi.'), findsOneWidget);

    auth.resetError = null;
    await tester.tap(find.text('Kirim tautan'));
    await tester.pumpAndSettle();
    expect(auth.resets, ['sinta@example.test']);
    expect(field, findsNothing);
    expect(find.textContaining('Kalau email itu terdaftar'), findsOneWidget);

    // Registering has nothing to reset.
    await _tap(tester, find.text('Belum punya akun? Daftar'));
    expect(find.text('Lupa kata sandi?'), findsNothing);
  });

  testWidgets('Tanpa konfigurasi Firebase, aplikasi menampilkan petunjuk', (
    tester,
  ) async {
    await tester.pumpWidget(const MyApp());
    expect(find.text('Firebase belum dikonfigurasi.'), findsOneWidget);
    expect(find.byKey(const ValueKey('page-home')), findsNothing);
  });
}
