import 'dart:math' as math;

import 'package:flutter/semantics.dart' show SemanticsRole;
import 'package:material_ui/material_ui.dart';

enum _Section {
  home('Beranda', Icons.home_outlined),
  map('Peta', Icons.map_outlined),
  report('Lapor', Icons.add_a_photo_outlined),
  activities('Aksi Saya', Icons.volunteer_activism_outlined),
  profile('Profil', Icons.person_outline);

  const _Section(this.title, this.icon);

  final String title;
  final IconData icon;
}

class ReresikShell extends StatefulWidget {
  const ReresikShell({super.key, required this.profile});

  final Widget profile;

  @override
  State<ReresikShell> createState() => _ReresikShellState();
}

class _ReresikShellState extends State<ReresikShell> {
  _Section _section = _Section.home;

  void _select(_Section section) => setState(() => _section = section);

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
            _Section.profile => [widget.profile],
          },
        ),
      ),
      bottomNavigationBar: _ReresikNavigationBar(
        selected: _section,
        onSelected: _select,
      ),
    );
  }
}

class _ReresikNavigationBar extends StatelessWidget {
  const _ReresikNavigationBar({
    required this.selected,
    required this.onSelected,
  });

  static const double _iconTop = 10;
  static const double _iconHeight = 32;

  final _Section selected;
  final ValueChanged<_Section> onSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Material(
      key: const ValueKey('reresik-navigation-bar'),
      color: colors.surfaceContainer,
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 80,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final slotWidth = constraints.maxWidth / _Section.values.length;

              return Stack(
                children: [
                  AnimatedPositionedDirectional(
                    duration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 220),
                    curve: Curves.easeOutCubic,
                    start: slotWidth * selected.index,
                    top: _iconTop,
                    width: slotWidth,
                    child: Center(
                      child: DecoratedBox(
                        key: const ValueKey('navigation-selection-indicator'),
                        decoration: ShapeDecoration(
                          color: colors.secondaryContainer,
                          shape: const StadiumBorder(),
                        ),
                        child: SizedBox(
                          width: math.min(64, slotWidth * .94),
                          height: _iconHeight,
                        ),
                      ),
                    ),
                  ),
                  Positioned.fill(
                    child: Semantics(
                      role: SemanticsRole.tabBar,
                      explicitChildNodes: true,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final section in _Section.values)
                            Expanded(
                              child: _NavigationTab(
                                section: section,
                                selected: section == selected,
                                onTap: () => onSelected(section),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _NavigationTab extends StatelessWidget {
  const _NavigationTab({
    required this.section,
    required this.selected,
    required this.onTap,
  });

  final _Section section;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isReport = section == _Section.report;
    final icon = Icon(
      section.icon,
      color: isReport ? const Color(0xFF3B2D00) : theme.colorScheme.onSurface,
    );

    return Semantics(
      role: SemanticsRole.tab,
      selected: selected,
      child: InkWell(
        onTap: onTap,
        splashFactory: NoSplash.splashFactory,
        highlightColor: Colors.transparent,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            2,
            _ReresikNavigationBar._iconTop,
            2,
            0,
          ),
          child: Column(
            children: [
              SizedBox(
                height: _ReresikNavigationBar._iconHeight,
                child: Center(
                  child: isReport
                      ? DecoratedBox(
                          decoration: const ShapeDecoration(
                            color: Color(0xFFFFD86B),
                            shape: StadiumBorder(),
                          ),
                          child: SizedBox(
                            width: 48,
                            height: double.infinity,
                            child: icon,
                          ),
                        )
                      : icon,
                ),
              ),
              const SizedBox(height: 4),
              MediaQuery.withClampedTextScaling(
                maxScaleFactor: 1.3,
                child: Text(
                  section.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelMedium,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
