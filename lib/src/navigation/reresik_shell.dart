import 'package:material_ui/material_ui.dart';

enum _Section {
  home('Beranda', Icons.home_outlined, Icons.home),
  map('Peta', Icons.map_outlined, Icons.map),
  report('Lapor', Icons.add_a_photo_outlined, Icons.add_a_photo),
  activities(
    'Aksi Saya',
    Icons.volunteer_activism_outlined,
    Icons.volunteer_activism,
  ),
  profile('Profil', Icons.person_outline, Icons.person);

  const _Section(this.title, this.icon, this.selectedIcon);

  final String title;
  final IconData icon;
  final IconData selectedIcon;
}

class ReresikShell extends StatefulWidget {
  const ReresikShell({super.key});

  @override
  State<ReresikShell> createState() => _ReresikShellState();
}

class _ReresikShellState extends State<ReresikShell> {
  _Section _section = _Section.home;

  void _select(_Section section) => setState(() => _section = section);

  Widget _destinationIcon(_Section section, {bool selected = false}) {
    final icon = selected ? section.selectedIcon : section.icon;
    if (section != _Section.report) return Icon(icon);

    return DecoratedBox(
      decoration: const ShapeDecoration(
        color: Color(0xFFFFD86B),
        shape: StadiumBorder(),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        child: Icon(icon, color: const Color(0xFF3B2D00)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(_section.title)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: switch (_section) {
            _Section.home => [
              Text(
                'Reresik',
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              const SizedBox(height: 8),
              const Text('Bersih bersama, mulai dari kita.'),
              const SizedBox(height: 24),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: FilledButton.icon(
                  onPressed: () => _select(_Section.report),
                  icon: const Icon(Icons.add_a_photo_outlined),
                  label: const Text('Buat laporan'),
                ),
              ),
            ],
            _Section.map => [const Text('Peta titik sampah belum tersedia.')],
            _Section.report => [const Text('Form laporan belum tersedia.')],
            _Section.activities => [const Text('Riwayat aksi belum tersedia.')],
            _Section.profile => [const Text('Pengaturan akun belum tersedia.')],
          },
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _section.index,
        onDestinationSelected: (index) => _select(_Section.values[index]),
        destinations: [
          for (final section in _Section.values)
            NavigationDestination(
              icon: _destinationIcon(section),
              selectedIcon: _destinationIcon(section, selected: true),
              label: section.title,
            ),
        ],
      ),
    );
  }
}
