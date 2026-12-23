part of 'reresik_shell.dart';

/// White bar from the mockup. Lapor rises above it as a green circle.
class _ReresikNavigationBar extends StatelessWidget {
  const _ReresikNavigationBar({
    required this.selected,
    required this.onSelected,
  });

  /// Space above the white surface that the Lapor circle rises into.
  static const double _rise = 16;

  final _Section selected;
  final ValueChanged<_Section> onSelected;

  @override
  Widget build(BuildContext context) => Material(
    key: const ValueKey('reresik-navigation-bar'),
    type: MaterialType.transparency,
    child: Stack(
      children: [
        Positioned.fill(
          top: _rise,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: ReresikPalette.of(context).card,
              boxShadow: [
                BoxShadow(
                  color: ReresikPalette.of(context).shadow,
                  blurRadius: 14,
                  offset: const Offset(0, -1),
                ),
              ],
            ),
          ),
        ),
        SafeArea(
          top: false,
          child: SizedBox(
            height: 84,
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
        ),
      ],
    ),
  );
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
    final isReport = section == _Section.report;
    final color = selected || isReport
        ? ReresikPalette.of(context).primary
        : ReresikPalette.of(context).mutedText;

    return Semantics(
      role: SemanticsRole.tab,
      selected: selected,
      child: InkWell(
        onTap: onTap,
        splashFactory: NoSplash.splashFactory,
        highlightColor: Colors.transparent,
        hoverColor: Colors.transparent,
        child: Column(
          children: [
            SizedBox(
              height: 56,
              child: isReport
                  ? Center(
                      child: DecoratedBox(
                        key: const ValueKey('navigation-report-button'),
                        decoration: BoxDecoration(
                          color: ReresikPalette.leaf,
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: ReresikPalette.of(context).shadow,
                              blurRadius: 12,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: SizedBox.square(
                          dimension: 52,
                          child: Icon(section.icon, color: Colors.white),
                        ),
                      ),
                    )
                  : Align(
                      alignment: const Alignment(0, .75),
                      child: Icon(
                        selected ? section.selectedIcon : section.icon,
                        color: color,
                      ),
                    ),
            ),
            const SizedBox(height: 4),
            MediaQuery.withClampedTextScaling(
              maxScaleFactor: 1.3,
              child: Text(
                section.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: selected || isReport
                      ? ReresikPalette.of(context).primary
                      : color,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
