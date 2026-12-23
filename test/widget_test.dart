import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:reresik/main.dart';
import 'package:reresik/src/auth/auth_service.dart';

import 'support/fake_auth_service.dart';
import 'support/fake_report_services.dart';

Future<void> _openApp(WidgetTester tester) async {
  final auth = FakeAuthService(
    const ReresikUser(uid: 'member', email: 'user@example.test'),
  );
  addTearDown(auth.dispose);
  await tester.pumpWidget(MyApp(auth: auth, reports: fakeReportServices()));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Navigasi bawah membuka kelima halaman Reresik', (tester) async {
    await _openApp(tester);

    final bar = find.byKey(const ValueKey('reresik-navigation-bar'));
    const titles = ['Beranda', 'Peta', 'Lapor', 'Aksi Saya', 'Profil'];

    expect(find.byKey(const ValueKey('page-home')), findsOneWidget);

    for (final index in [1, 2, 3, 4, 0]) {
      final title = titles[index];
      await tester.tap(
        title == 'Lapor'
            ? find.byKey(const ValueKey('navigation-report-button'))
            : find.descendant(of: bar, matching: find.text(title)),
      );
      await tester.pumpAndSettle();

      expect(
        title == 'Beranda'
            ? find.byKey(const ValueKey('page-home'))
            : find.widgetWithText(AppBar, title),
        findsOneWidget,
      );
      if (title == 'Peta') {
        expect(find.text('Peta laporan saya'), findsOneWidget);
      }
    }
  });

  testWidgets('Tombol + dari Beranda membuka form Lapor', (tester) async {
    await _openApp(tester);

    await tester.tap(find.byKey(const ValueKey('navigation-report-button')));
    await tester.pumpAndSettle();

    expect(find.widgetWithText(AppBar, 'Lapor'), findsOneWidget);
    expect(find.text('Buka kamera'), findsOneWidget);
  });

  testWidgets('Hanya menu aktif yang memakai ikon terisi', (tester) async {
    await _openApp(tester);

    expect(find.byIcon(Icons.home), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('reresik-navigation-bar')),
        matching: find.byIcon(Icons.map_outlined),
      ),
      findsOneWidget,
    );
    final homeCenter = tester.getCenter(find.byIcon(Icons.home));

    await tester.tap(find.text('Peta'));
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.map), findsOneWidget);
    expect(find.byIcon(Icons.home), findsNothing);
    expect(tester.getCenter(find.byIcon(Icons.home_outlined)), homeCenter);
  });

  testWidgets('Tombol Lapor di tengah dan dapat diketuk di tepinya', (
    tester,
  ) async {
    await _openApp(tester);

    final button = find.byKey(const ValueKey('navigation-report-button'));
    final bar = find.byKey(const ValueKey('reresik-navigation-bar'));
    final rect = tester.getRect(button);
    expect(rect.center.dx, tester.getCenter(bar).dx);
    expect(rect.size, const Size.square(50));

    await tester.tapAt(rect.topCenter + const Offset(0, 3));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppBar, 'Lapor'), findsOneWidget);
  });

  testWidgets('Sorotan hijau bergeser ke tab yang dipilih', (tester) async {
    await _openApp(tester);
    final pill = find.byKey(const ValueKey('navigation-highlight'));
    double center() => tester.getCenter(pill).dx;
    final start = center();
    final target = tester.getCenter(find.text('Profil')).dx;
    expect(start, closeTo(tester.getCenter(find.text('Beranda')).dx, 1));

    await tester.tap(find.text('Profil'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    expect(center(), greaterThan(start));
    expect(center(), lessThan(target));
    await tester.pumpAndSettle();
    expect(center(), closeTo(target, 1));

    // The + button has its own colour, so the pill fades out beneath it.
    await tester.tap(find.byKey(const ValueKey('navigation-report-button')));
    await tester.pumpAndSettle();
    final fade = find.descendant(
      of: pill,
      matching: find.byType(AnimatedOpacity),
    );
    expect(tester.widget<AnimatedOpacity>(fade).opacity, 0);
  });

  testWidgets('Sorotan langsung pindah bila animasi HP dimatikan', (
    tester,
  ) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await _openApp(tester);
    await tester.tap(find.text('Peta'));
    await tester.pump();
    await tester.pump();
    expect(
      tester.getCenter(find.byKey(const ValueKey('navigation-highlight'))).dx,
      closeTo(tester.getCenter(find.text('Peta').last).dx, 1),
    );
  });
}
