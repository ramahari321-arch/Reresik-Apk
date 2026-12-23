import 'package:material_ui/material_ui.dart';

import '../ui/theme.dart';

/// Tabs inside Aksi Saya.
enum ActivityView {
  reports('Laporan'),
  joined('Diikuti'),
  donations('Donasi'),
  invitations('Undangan');

  const ActivityView(this.label);

  final String label;
}

class ActivityTabs extends StatelessWidget {
  const ActivityTabs({
    super.key,
    required this.views,
    required this.selected,
    required this.badges,
    required this.onSelected,
  });

  final List<ActivityView> views;
  final ActivityView selected;
  final Map<ActivityView, String> badges;
  final ValueChanged<ActivityView> onSelected;

  @override
  Widget build(BuildContext context) {
    final palette = ReresikPalette.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: palette.cardBorder)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(
          children: [
            for (final view in views)
              _KeepVisible(
                active: view == selected,
                child: Semantics(
                  container: true,
                  button: true,
                  selected: view == selected,
                  child: InkWell(
                    onTap: () => onSelected(view),
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 48),
                      margin: const EdgeInsets.symmetric(horizontal: 12),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        border: Border(
                          bottom: BorderSide(
                            width: 3,
                            color: view == selected
                                ? palette.primary
                                : Colors.transparent,
                          ),
                        ),
                      ),
                      child: Row(
                        children: [
                          Text(
                            view.label,
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w600,
                              color: view == selected
                                  ? palette.primary
                                  : palette.mutedText,
                            ),
                          ),
                          if (badges[view] case final badge?) ...[
                            const SizedBox(width: 6),
                            Container(
                              constraints: const BoxConstraints(minWidth: 20),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: view == selected
                                    ? palette.primary
                                    : palette.softGreen,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                badge,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: view == selected
                                      ? palette.onPrimary
                                      : palette.onSoftGreen,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Scrolls the chosen tab fully into view, also when opened from elsewhere.
class _KeepVisible extends StatefulWidget {
  const _KeepVisible({required this.active, required this.child});

  final bool active;
  final Widget child;

  @override
  State<_KeepVisible> createState() => _KeepVisibleState();
}

class _KeepVisibleState extends State<_KeepVisible> {
  @override
  void initState() {
    super.initState();
    if (widget.active) _reveal();
  }

  @override
  void didUpdateWidget(_KeepVisible oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active) _reveal();
  }

  void _reveal() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!mounted) return;
    Scrollable.of(context).position
        .ensureVisible(context.findRenderObject()!, alignment: .5);
  });

  @override
  Widget build(BuildContext context) => widget.child;
}
