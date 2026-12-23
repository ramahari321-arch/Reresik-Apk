import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:reresik/main.dart';
import 'package:reresik/src/auth/auth_service.dart';
import 'package:reresik/src/notification/app_notification.dart';
import 'package:reresik/src/notification/push_service.dart';
import 'package:reresik/src/onboarding/feature_guide.dart';
import 'package:reresik/src/onboarding/intro_setting.dart';
import 'package:reresik/src/onboarding/onboarding_screen.dart';
import 'package:reresik/src/ui/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_auth_service.dart';
import 'support/fake_report_services.dart';

const _user = ReresikUser(uid: 'member', email: 'user@example.test');

class _Push implements PushService {
  _Push({this.allowed = false});

  bool allowed;
  int requests = 0;
  final registered = <String>[];

  @override
  final received = ChangeNotifier();
  @override
  final tapped = ValueNotifier<PushTap?>(null);

  @override
  Future<bool> isAllowed() async => allowed;
  @override
  Future<bool> requestPermission() async {
    requests++;
    return allowed = true;
  }

  @override
  Future<void> disable(String uid) async => allowed = false;
  @override
  Future<void> register(String uid) async => registered.add(uid);
  @override
  Future<void> unregister(String uid) async {}
  @override
  Future<void> scheduleReminders(
    String uid,
    List<WorkPartyReminder> reminders,
  ) async {}
}

Future<IntroSetting> _load([Map<String, Object>? stored]) async {
  if (stored != null) SharedPreferences.setMockInitialValues(stored);
  final setting = await IntroSetting.load();
  addTearDown(setting.dispose);
  return setting;
}

Future<void> _open(
  WidgetTester tester,
  IntroSetting intro, {
  ReresikUser? user = _user,
  String? listingId,
  PushService? push,
}) async {
  final auth = FakeAuthService(user);
  addTearDown(auth.dispose);
  await tester.pumpWidget(
    MyApp(
      auth: auth,
      reports: fakeReportServices(),
      intro: intro,
      push: push,
      initialListingId: listingId,
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _next(WidgetTester tester, [int times = 1]) async {
  for (var i = 0; i < times; i++) {
    await tester.tap(find.text('Lanjut'));
    await tester.pumpAndSettle();
  }
}

/// Guides wait for the page to settle first.
Future<void> _awaitGuide(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 1));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Onboarding menunggu login', (tester) async {
    await _open(tester, await _load({}), user: null);
    expect(find.byType(OnboardingScreen), findsNothing);
    expect(find.text('Kata sandi'), findsOneWidget);
  });

  testWidgets('Lima slide tampil sekali setelah login', (tester) async {
    await _open(tester, await _load({}));
    expect(find.text('Lapor sampah dalam semenit'), findsOneWidget);
    expect(find.text('Kembali'), findsNothing);
    await _next(tester, 4);
    expect(find.text('Jangan lewatkan kabar penting'), findsOneWidget);
    expect(find.text('Lewati'), findsNothing);

    await tester.tap(find.text('Mulai'));
    await tester.pumpAndSettle();
    expect(find.byType(OnboardingScreen), findsNothing);
    expect(find.byKey(const ValueKey('page-home')), findsOneWidget);
    expect((await _load()).onboarded, isTrue);
  });

  testWidgets('Lewati membuka slide notifikasi dan izin diminta', (
    tester,
  ) async {
    final push = _Push();
    await _open(tester, await _load({}), push: push);
    await tester.tap(find.text('Lewati'));
    await tester.pumpAndSettle();
    expect(push.requests, 0);
    await tester.tap(find.text('Aktifkan notifikasi'));
    await tester.pumpAndSettle();
    expect(push.requests, 1);
    expect(push.registered, contains('member'));
    expect(find.byType(OnboardingScreen), findsNothing);
  });

  testWidgets('Nanti saja tidak meminta izin', (tester) async {
    final push = _Push();
    await _open(tester, await _load({}), push: push);
    await tester.tap(find.text('Lewati'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Nanti saja'));
    await tester.pumpAndSettle();
    expect(push.requests, 0);
    expect(find.byType(OnboardingScreen), findsNothing);
  });

  testWidgets('Izin yang sudah ada tidak ditawarkan lagi', (tester) async {
    await _open(tester, await _load({}), push: _Push(allowed: true));
    await tester.tap(find.text('Lewati'));
    await tester.pumpAndSettle();
    expect(find.text('Aktifkan notifikasi'), findsNothing);
    expect(find.text('Mulai'), findsOneWidget);
  });

  testWidgets('Tautan kerja bakti didahulukan', (tester) async {
    final setting = await _load({});
    await _open(tester, setting, listingId: 'a' * 20);
    expect(find.byType(OnboardingScreen), findsNothing);
    expect(setting.onboarded, isFalse);
  });

  testWidgets('Tombol kembali dan geser membuka slide sebelumnya', (
    tester,
  ) async {
    await _open(tester, await _load({}));
    await _next(tester);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Lapor sampah dalam semenit'), findsOneWidget);
    await tester.fling(
      find.text('Lapor sampah dalam semenit'),
      const Offset(-300, 0),
      1000,
    );
    await tester.pumpAndSettle();
    expect(find.text('Gerakkan warga sekitar'), findsOneWidget);
  });

  testWidgets('Onboarding muat di layar kecil dengan teks besar', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: reresikTheme(Brightness.dark),
        home: MediaQuery.withClampedTextScaling(
          minScaleFactor: 2,
          child: OnboardingScreen(uid: 'member', onDone: () {}),
        ),
      ),
    );
    for (var i = 0; i < 4; i++) {
      await tester.ensureVisible(find.text('Lanjut'));
      await tester.pump();
      await _next(tester);
    }
    expect(find.text('Mulai'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  group('Panduan', () {
    const onboarded = {IntroSetting.onboardedKey: true};

    testWidgets('Beranda disorot sekali, langkah demi langkah', (tester) async {
      await _open(tester, await _load({...onboarded}));
      expect(find.textContaining('PANDUAN'), findsNothing);
      await _awaitGuide(tester);
      // Without a notification feed or an event four targets remain.
      expect(find.text('PANDUAN · 1/4'), findsOneWidget);
      expect(find.text('Cari aksi'), findsOneWidget);
      await _next(tester, 3);
      expect(find.text('PANDUAN · 4/4'), findsOneWidget);
      await tester.tap(find.text('Mengerti'));
      await _awaitGuide(tester);
      expect(find.textContaining('PANDUAN'), findsNothing);

      final reloaded = await _load();
      expect(reloaded.isSeen('nav-lapor'), isTrue);
      expect(reloaded.isSeen('bell'), isFalse);
    });

    testWidgets('Isi yang telat dimuat ikut disorot', (tester) async {
      final setting = await _load({...onboarded});
      Widget page({required bool loaded}) => MaterialApp(
        home: FeatureGuide(
          setting: setting,
          guide: 'beranda',
          child: Column(
            children: [
              const GuideTarget('bell', child: Text('Lonceng')),
              if (loaded) const GuideTarget('event-card', child: Text('Kartu')),
              const GuideTarget('nav-lapor', child: Text('Tambah')),
            ],
          ),
        ),
      );
      await tester.pumpWidget(page(loaded: false));
      await _awaitGuide(tester);
      expect(find.text('PANDUAN · 1/2'), findsOneWidget);
      await tester.pumpWidget(page(loaded: true));
      await tester.pumpAndSettle();
      expect(find.text('PANDUAN · 1/3'), findsOneWidget);
      await _next(tester);
      expect(find.text('Kartu kerja bakti'), findsOneWidget);
    });

    testWidgets('Halaman di bawah panduan tidak bisa dipencet', (tester) async {
      await _open(tester, await _load({...onboarded}));
      await _awaitGuide(tester);
      await tester.tap(find.text('Profil'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('page-home')), findsOneWidget);
    });

    testWidgets('Tombol kembali menutup panduan, bukan aplikasi', (
      tester,
    ) async {
      final setting = await _load({...onboarded});
      await _open(tester, setting);
      await _awaitGuide(tester);
      await tester.binding.handlePopRoute();
      await _awaitGuide(tester);
      expect(find.textContaining('PANDUAN'), findsNothing);
      expect(setting.isSeen('map-btn'), isTrue);
    });

    testWidgets('Lihat ulang panduan mengulang semuanya', (tester) async {
      final setting = await _load({
        ...onboarded,
        IntroSetting.seenKey: [
          for (final guide in featureGuides.values)
            for (final step in guide) step.target,
        ],
      });
      await _open(tester, setting);
      await tester.tap(find.text('Profil'));
      await _awaitGuide(tester);
      expect(find.textContaining('PANDUAN'), findsNothing);

      await tester.ensureVisible(find.text('Lihat ulang panduan'));
      await tester.pump();
      await tester.tap(find.text('Lihat ulang panduan'));
      await tester.pumpAndSettle();
      await _next(tester, 4);
      await tester.tap(find.text('Selesai'));
      await tester.pumpAndSettle();
      await _awaitGuide(tester);
      expect(find.textContaining('PANDUAN · 1/'), findsOneWidget);
      expect(setting.isSeen('nav-lapor'), isFalse);
    });

    testWidgets('Kartu tetap di dalam layar kecil dengan teks besar', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await _open(tester, await _load({...onboarded}));
      await _awaitGuide(tester);
      final button = tester.getRect(
        find.widgetWithText(FilledButton, 'Lanjut'),
      );
      expect(button.top, greaterThanOrEqualTo(0));
      expect(button.bottom, lessThanOrEqualTo(568));
    });
  });
}
