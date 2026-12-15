import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:reresik/main.dart';

import 'support/fake_auth_service.dart';

Finder _field(String label) => find.byWidgetPredicate(
  (widget) => widget is TextField && widget.decoration?.labelText == label,
);

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.tap(target);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Pengguna tanpa sesi tidak langsung membuka Beranda', (
    tester,
  ) async {
    final auth = FakeAuthService();
    addTearDown(auth.dispose);
    await tester.pumpWidget(MyApp(auth: auth));
    await tester.pumpAndSettle();

    expect(find.widgetWithText(AppBar, 'Beranda'), findsNothing);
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

    await tester.enterText(_field('Nama lengkap'), ' Sinta ');
    await tester.enterText(_field('Email'), 'sinta@example.test');
    await tester.enterText(_field('Kata sandi'), 'TestPass123');
    await _tap(tester, find.widgetWithText(FilledButton, 'Daftar'));
    expect(find.widgetWithText(AppBar, 'Beranda'), findsOneWidget);

    await _tap(tester, find.text('Profil'));
    expect(find.text('Sinta'), findsOneWidget);
    expect(find.text('sinta@example.test'), findsOneWidget);
    await _tap(tester, find.text('Keluar'));
    expect(find.widgetWithText(FilledButton, 'Masuk'), findsOneWidget);

    await tester.enterText(_field('Email'), 'sinta@example.test');
    await tester.enterText(_field('Kata sandi'), 'wrong-password');
    await _tap(tester, find.widgetWithText(FilledButton, 'Masuk'));
    expect(find.text('Email atau kata sandi salah.'), findsOneWidget);
    expect(find.widgetWithText(AppBar, 'Beranda'), findsNothing);

    await tester.enterText(_field('Kata sandi'), 'TestPass123');
    await _tap(tester, find.widgetWithText(FilledButton, 'Masuk'));
    expect(find.widgetWithText(AppBar, 'Beranda'), findsOneWidget);
  });

  testWidgets('Tanpa konfigurasi Firebase, aplikasi menampilkan petunjuk', (
    tester,
  ) async {
    await tester.pumpWidget(const MyApp());
    expect(find.text('Firebase belum dikonfigurasi.'), findsOneWidget);
    expect(find.widgetWithText(AppBar, 'Beranda'), findsNothing);
  });
}
