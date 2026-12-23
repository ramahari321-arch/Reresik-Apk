import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:reresik/main.dart';
import 'package:reresik/src/auth/auth_service.dart';
import 'package:reresik/src/onboarding/onboarding.dart';
import 'package:reresik/src/ui/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_auth_service.dart';
import 'support/fake_report_services.dart';

Future<void> _open(
  WidgetTester tester,
  OnboardingSetting onboarding, {
  ReresikUser? user,
  String? listingId,
}) async {
  final auth = FakeAuthService(user);
  addTearDown(auth.dispose);
  await tester.pumpWidget(
    MyApp(
      auth: auth,
      reports: fakeReportServices(),
      onboarding: onboarding,
      initialListingId: listingId,
    ),
  );
  await tester.pumpAndSettle();
}

Future<OnboardingSetting> _load([Map<String, Object>? stored]) async {
  if (stored != null) SharedPreferences.setMockInitialValues(stored);
  final setting = await OnboardingSetting.load();
  addTearDown(setting.dispose);
  return setting;
}

void main() {
  testWidgets('Tiga slide tampil sekali sebelum halaman masuk', (tester) async {
    await _open(tester, await _load({}));
    expect(find.text('Laporkan sampah di sekitarmu'), findsOneWidget);
    expect(find.text('Email'), findsNothing);

    await tester.tap(find.text('Lanjut'));
    await tester.pumpAndSettle();
    expect(find.text('Bersihkan bareng-bareng'), findsOneWidget);

    await tester.tap(find.text('Lanjut'));
    await tester.pumpAndSettle();
    expect(find.text('Kirim bukti sampai selesai'), findsOneWidget);
    expect(find.text('Lewati'), findsNothing);

    await tester.tap(find.text('Mulai'));
    await tester.pumpAndSettle();
    expect(find.byType(OnboardingScreen), findsNothing);
    expect(find.text('Email'), findsOneWidget);
    expect((await _load()).value, isTrue);
  });

  testWidgets('Lewati langsung ke halaman masuk dan tersimpan', (tester) async {
    await _open(tester, await _load({}));
    await tester.tap(find.text('Lewati'));
    await tester.pumpAndSettle();
    expect(find.text('Email'), findsOneWidget);
    expect((await _load()).value, isTrue);
  });

  testWidgets('Tidak tampil lagi setelah selesai', (tester) async {
    await _open(tester, await _load({OnboardingSetting.storageKey: true}));
    expect(find.byType(OnboardingScreen), findsNothing);
  });

  testWidgets('Tautan kerja bakti didahulukan', (tester) async {
    final setting = await _load({});
    await _open(tester, setting, listingId: 'a' * 20);
    expect(find.byType(OnboardingScreen), findsNothing);
    expect(setting.value, isFalse);
  });

  testWidgets('Tombol kembali membuka slide sebelumnya', (tester) async {
    await _open(tester, await _load({}));
    await tester.tap(find.text('Lanjut'));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Laporkan sampah di sekitarmu'), findsOneWidget);
  });

  testWidgets('Profil membuka tutorial lagi lalu kembali', (tester) async {
    await _open(
      tester,
      await _load({OnboardingSetting.storageKey: true}),
      user: const ReresikUser(uid: 'member', email: 'user@example.test'),
    );
    await tester.tap(find.text('Profil'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Lihat tutorial lagi'));
    await tester.tap(find.text('Lihat tutorial lagi'));
    await tester.pumpAndSettle();
    for (var i = 0; i < 2; i++) {
      await tester.tap(find.text('Lanjut'));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('Selesai'));
    await tester.pumpAndSettle();
    expect(find.byType(OnboardingScreen), findsNothing);
    expect(find.text('Lihat tutorial lagi'), findsOneWidget);
  });

  testWidgets('Muat di layar kecil dengan teks besar', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: reresikTheme(Brightness.dark),
        home: MediaQuery.withClampedTextScaling(
          minScaleFactor: 2,
          child: OnboardingScreen(onDone: () {}),
        ),
      ),
    );
    for (var i = 0; i < 2; i++) {
      await tester.tap(find.text('Lanjut'));
      await tester.pumpAndSettle();
    }
    expect(find.text('Mulai'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
