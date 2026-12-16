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
  const indicator = ValueKey('navigation-selection-indicator');

  testWidgets('Navigasi bawah membuka kelima halaman Reresik', (tester) async {
    await _openApp(tester);

    final bar = find.byKey(const ValueKey('reresik-navigation-bar'));
    const titles = ['Beranda', 'Peta', 'Lapor', 'Aksi Saya', 'Profil'];

    expect(find.widgetWithText(AppBar, 'Beranda'), findsOneWidget);

    for (final index in [1, 2, 3, 4, 0]) {
      final title = titles[index];
      await tester.tap(find.descendant(of: bar, matching: find.text(title)));
      await tester.pumpAndSettle();

      expect(find.widgetWithText(AppBar, title), findsOneWidget);
      if (title == 'Peta') {
        expect(find.text('Peta laporan saya'), findsOneWidget);
      }
    }
  });

  testWidgets('Tombol Lapor dari Beranda memilih menu Lapor', (tester) async {
    await _openApp(tester);

    await tester.tap(find.text('Buat laporan'));
    await tester.pumpAndSettle();

    expect(find.widgetWithText(AppBar, 'Lapor'), findsOneWidget);
    expect(
      tester.getCenter(find.byKey(indicator)),
      tester.getCenter(find.byIcon(Icons.add_a_photo_outlined)),
    );
    expect(find.text('Buat laporan'), findsNothing);
    expect(find.text('Buka kamera'), findsOneWidget);
  });

  testWidgets('Indikator bergeser sementara ikon dan label tetap', (
    tester,
  ) async {
    await _openApp(tester);

    final marker = find.byKey(indicator);
    final homeIcon = find.byIcon(Icons.home_outlined);
    final mapIcon = find.byIcon(Icons.map_outlined);
    final mapLabel = find.text('Peta');
    expect(marker, findsOneWidget);
    final homeCenter = tester.getCenter(homeIcon);
    final mapCenter = tester.getCenter(mapIcon);
    final labelCenter = tester.getCenter(mapLabel);
    final markerSize = tester.getSize(marker);
    expect(tester.getCenter(marker), homeCenter);

    await tester.tap(mapLabel);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 90));

    final slidingCenter = tester.getCenter(marker);
    expect(
      slidingCenter.dx,
      allOf(greaterThan(homeCenter.dx), lessThan(mapCenter.dx)),
    );
    expect(slidingCenter.dy, homeCenter.dy);
    expect(tester.getSize(marker), markerSize);
    expect(tester.getCenter(homeIcon), homeCenter);
    expect(tester.getCenter(mapIcon), mapCenter);

    await tester.pumpAndSettle();
    expect(tester.getCenter(marker), mapCenter);
    expect(tester.getCenter(homeIcon), homeCenter);
    expect(tester.getCenter(mapIcon), mapCenter);
    expect(tester.getCenter(mapLabel.last), labelCenter);
  });

  testWidgets('Indikator langsung pindah saat animasi dimatikan', (
    tester,
  ) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await _openApp(tester);

    await tester.tap(find.text('Profil'));
    await tester.pump();

    expect(
      tester.getCenter(find.byKey(indicator)),
      tester.getCenter(find.byIcon(Icons.person_outline)),
    );
  });
}
