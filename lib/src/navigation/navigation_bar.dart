part of 'reresik_shell.dart';

/// Floating bar from the design. Pages scroll behind it.
class _ReresikNavigationBar extends StatelessWidget {
  const _ReresikNavigationBar({
    required this.selected,
    required this.onSelected,
  });

  final _Section selected;
  final ValueChanged<_Section> onSelected;

  @override
  Widget build(BuildContext context) {
    final palette = ReresikPalette.of(context);
    final radius = BorderRadius.circular(30);
    return SafeArea(
      key: const ValueKey('reresik-navigation-bar'),
      top: false,
      minimum: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: radius,
                boxShadow: [
                  BoxShadow(
                    color: palette.shadow,
                    blurRadius: 24,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: radius,
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                  child: Material(
                    color: palette.card.withValues(alpha: .88),
                    shape: RoundedRectangleBorder(
                      borderRadius: radius,
                      side: BorderSide(color: palette.cardBorder),
                    ),
                    child: SizedBox(
                      height: 68,
                      child: Semantics(
                        role: SemanticsRole.tabBar,
                        explicitChildNodes: true,
                        child: LayoutBuilder(
                          builder: (context, constraints) => Stack(
                            fit: StackFit.expand,
                            children: [
                              _highlight(context, constraints.maxWidth),
                              Row(
                                children: [
                                  const SizedBox(width: 6),
                                  for (final section in _Section.values)
                                    Expanded(
                                      child: GuideTarget(
                                        switch (section) {
                                          _Section.report => 'nav-lapor',
                                          _ => null,
                                        },
                                        child: _NavigationTab(
                                          section: section,
                                          selected: section == selected,
                                          onTap: () => onSelected(section),
                                        ),
                                      ),
                                    ),
                                  const SizedBox(width: 6),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Green pill that slides to the chosen tab. It fades under the + button,
  /// which has its own colour.
  Widget _highlight(BuildContext context, double width) {
    final cell = (width - 12) / _Section.values.length;
    final duration = _navigationDuration(context);
    return AnimatedPositionedDirectional(
      key: const ValueKey('navigation-highlight'),
      duration: duration,
      curve: Curves.easeOutCubic,
      start: 6 + selected.index * cell + 2,
      top: 6,
      bottom: 6,
      width: cell - 4,
      child: AnimatedOpacity(
        duration: duration,
        opacity: selected == _Section.report ? 0 : 1,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: ReresikPalette.of(context).softGreen,
            borderRadius: BorderRadius.circular(22),
          ),
        ),
      ),
    );
  }
}

/// Shared by the highlight and the labels, so they change together.
Duration _navigationDuration(BuildContext context) =>
    MediaQuery.disableAnimationsOf(context)
    ? Duration.zero
    : const Duration(milliseconds: 260);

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
    final palette = ReresikPalette.of(context);
    if (section == _Section.report) {
      return Semantics(
        role: SemanticsRole.tab,
        selected: selected,
        label: section.title,
        child: InkResponse(
          onTap: onTap,
          radius: 32,
          child: Center(
            child: Container(
              key: const ValueKey('navigation-report-button'),
              width: 50,
              height: 50,
              decoration: BoxDecoration(
                color: palette.primary,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: palette.shadow,
                    blurRadius: 12,
                    offset: const Offset(0, 5),
                  ),
                ],
              ),
              child: Icon(section.icon, color: palette.onPrimary, size: 26),
            ),
          ),
        ),
      );
    }
    final color = selected ? palette.onSoftGreen : palette.mutedText;
    final shape = BorderRadius.circular(22);
    return Semantics(
      role: SemanticsRole.tab,
      selected: selected,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: shape,
            onTap: onTap,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                TweenAnimationBuilder<Color?>(
                  tween: ColorTween(end: color),
                  duration: _navigationDuration(context),
                  builder: (context, color, _) => Icon(
                    selected ? section.selectedIcon : section.icon,
                    color: color,
                    size: 22,
                  ),
                ),
                const SizedBox(height: 2),
                MediaQuery.withClampedTextScaling(
                  maxScaleFactor: 1.3,
                  child: Text(
                    section.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: color,
                      fontSize: 11,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
