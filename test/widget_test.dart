import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:reresik/main.dart';

void main() {
  testWidgets('Navigasi bawah membuka kelima halaman Reresik', (tester) async {
    await tester.pumpWidget(const MyApp());

    final bar = find.byType(NavigationBar);
    const titles = ['Beranda', 'Peta', 'Lapor', 'Aksi Saya', 'Profil'];

    expect(tester.widget<NavigationBar>(bar).selectedIndex, 0);
    expect(find.widgetWithText(AppBar, 'Beranda'), findsOneWidget);

    for (final index in [1, 2, 3, 4, 0]) {
      final title = titles[index];
      await tester.tap(find.descendant(of: bar, matching: find.text(title)));
      await tester.pumpAndSettle();

      expect(tester.widget<NavigationBar>(bar).selectedIndex, index);
      expect(find.widgetWithText(AppBar, title), findsOneWidget);
    }
  });

  testWidgets('Tombol Lapor dari Beranda memilih menu Lapor', (tester) async {
    await tester.pumpWidget(const MyApp());

    await tester.tap(find.text('Buat laporan'));
    await tester.pumpAndSettle();

    expect(find.widgetWithText(AppBar, 'Lapor'), findsOneWidget);
    expect(
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      2,
    );
    expect(find.text('Buat laporan'), findsNothing);
  });
}
