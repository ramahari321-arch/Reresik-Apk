import 'dart:math' as math;

import 'package:flutter/semantics.dart' show SemanticsRole;
import 'package:material_ui/material_ui.dart';

import '../report/my_report_map_screen.dart';
import '../report/my_reports_screen.dart';
import '../report/report.dart';
import '../report/report_detail_screen.dart';
import '../report/report_screen.dart';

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
  const ReresikShell({
    super.key,
    required this.profile,
    required this.uid,
    this.reports,
  });

  final Widget profile;
  final String uid;
  final ReportServices? reports;

  @override
  State<ReresikShell> createState() => _ReresikShellState();
}

class _ReresikShellState extends State<ReresikShell> {
  _Section _section = _Section.home;
  String? _detailId;
  bool _mapVisited = false;

  void _select(_Section section) {
    if (section == _section && _detailId == null) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _section = section;
      _detailId = null;
      if (section == _Section.map) _mapVisited = true;
    });
  }

  void _openReport(String id, {_Section from = _Section.activities}) {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _section = from;
      _detailId = id;
    });
  }

  @override
  Widget build(BuildContext context) {
    final reporting = _section == _Section.report;
    final showingDetail = _detailId != null;
    final showingMap = _section == _Section.map && !showingDetail;
    final repository = widget.reports?.repository;
    return PopScope<Object?>(
      canPop: !showingDetail,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && showingDetail) _select(_section);
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(showingDetail ? 'Detail laporan' : _section.title),
          leading: showingDetail
              ? IconButton(
                  icon: const BackButtonIcon(),
                  tooltip: _section == _Section.map
                      ? 'Kembali ke peta'
                      : 'Kembali ke daftar laporan',
                  onPressed: () => _select(_section),
                )
              : null,
        ),
        body: SafeArea(
          child: IndexedStack(
            index: reporting ? 1 : (showingMap ? 2 : 0),
            children: [
              _buildSection(context),
              TickerMode(
                enabled: reporting,
                child: ExcludeFocus(
                  excluding: !reporting,
                  child: ReportScreen(
                    uid: widget.uid,
                    active: reporting,
                    services: widget.reports,
                    onViewReport: _openReport,
                  ),
                ),
              ),
              if (_mapVisited)
                TickerMode(
                  enabled: showingMap,
                  child: ExcludeFocus(
                    excluding: !showingMap,
                    child: MyReportMapScreen(
                      key: ValueKey((widget.uid, repository)),
                      uid: widget.uid,
                      repository: repository,
                      onOpenReport: (id) => _openReport(id, from: _Section.map),
                    ),
                  ),
                ),
            ],
          ),
        ),
        bottomNavigationBar: _ReresikNavigationBar(
          selected: _section,
          onSelected: _select,
        ),
      ),
    );
  }

  Widget _buildSection(BuildContext context) {
    final repository = widget.reports?.repository;
    final id = _detailId;
    if (repository != null && id != null) {
      return ReportDetailScreen(
        key: ValueKey((widget.uid, repository, id)),
        uid: widget.uid,
        reportId: id,
        repository: repository,
      );
    }
    if (_section == _Section.activities) {
      return MyReportsScreen(
        key: ValueKey((widget.uid, repository)),
        uid: widget.uid,
        repository: repository,
        onOpenReport: _openReport,
      );
    }
    return ListView(
      padding: const EdgeInsets.all(24),
      children: switch (_section) {
        _Section.home => [
          Text('Reresik', style: Theme.of(context).textTheme.headlineMedium),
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
        _Section.map || _Section.report || _Section.activities => [],
        _Section.profile => [widget.profile],
      },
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
