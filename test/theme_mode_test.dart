import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:reresik/main.dart';
import 'package:reresik/src/auth/auth_service.dart';
import 'package:reresik/src/ui/theme.dart';
import 'package:reresik/src/ui/theme_mode_setting.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_auth_service.dart';
import 'support/fake_report_services.dart';

double _contrast(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  return (math.max(la, lb) + .05) / (math.min(la, lb) + .05);
}

Future<void> _open(WidgetTester tester, ThemeModeSetting setting) async {
  final auth = FakeAuthService(
    const ReresikUser(uid: 'member', email: 'user@example.test'),
  );
  addTearDown(auth.dispose);
  await tester.pumpWidget(
    MyApp(auth: auth, reports: fakeReportServices(), themeMode: setting),
  );
  await tester.pumpAndSettle();
}

Brightness _brightness(WidgetTester tester) =>
    Theme.of(tester.element(find.byType(Scaffold).first)).brightness;

void main() {
  testWidgets('Setelan bawaan mengikuti HP', (tester) async {
    SharedPreferences.setMockInitialValues({});
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    final setting = await ThemeModeSetting.load();
    addTearDown(setting.dispose);
    expect(setting.value, ThemeMode.system);

    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    await _open(tester, setting);
    expect(_brightness(tester), Brightness.light);

    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    await tester.pumpAndSettle();
    expect(_brightness(tester), Brightness.dark);
  });

  testWidgets('Pilihan Gelap di Profil langsung berlaku dan tersimpan', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final setting = await ThemeModeSetting.load();
    addTearDown(setting.dispose);
    await _open(tester, setting);

    await tester.tap(find.text('Profil'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Gelap'));
    await tester.pumpAndSettle();
    expect(_brightness(tester), Brightness.dark);
    expect(find.text('Salin kode akun'), findsOneWidget);

    final reopened = await ThemeModeSetting.load();
    addTearDown(reopened.dispose);
    expect(reopened.value, ThemeMode.dark);
  });

  test('Nilai tersimpan yang rusak kembali mengikuti HP', () async {
    for (final broken in <Object>['ungu', 7, true]) {
      SharedPreferences.setMockInitialValues({
        ThemeModeSetting.storageKey: broken,
      });
      final setting = await ThemeModeSetting.load();
      expect(setting.value, ThemeMode.system);
      setting.dispose();
    }
  });

  test('Teks terbaca di kedua palet', () {
    for (final p in [ReresikPalette.light, ReresikPalette.dark]) {
      for (final (foreground, background) in [
        (p.text, p.background),
        (p.text, p.card),
        (p.mutedText, p.background),
        (p.mutedText, p.card),
        (p.primary, p.background),
        (p.primary, p.card),
        (p.onPrimary, p.primary),
        (Colors.white, p.headerStart),
        (Colors.white, p.headerEnd),
        (p.onSoftGreen, p.softGreen),
        (p.onSoftYellow, p.softYellow),
        (p.onSoftRed, p.softRed),
      ]) {
        expect(
          _contrast(foreground, background),
          greaterThanOrEqualTo(4.5),
          reason: '$foreground di atas $background',
        );
      }
    }
    // The Lapor symbol is an icon, which needs 3.
    expect(
      _contrast(Colors.white, ReresikPalette.leaf),
      greaterThanOrEqualTo(3),
    );
  });
}
