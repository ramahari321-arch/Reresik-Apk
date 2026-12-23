import 'package:material_ui/material_ui.dart';

import 'report.dart';
import '../onboarding/feature_guide.dart';
import '../ui/components.dart';
import '../ui/format.dart';
import '../ui/theme.dart';

enum _Order {
  newest('Terbaru'),
  oldest('Terlama');

  const _Order(this.label);

  final String label;
}

class MyReportsScreen extends StatefulWidget {
  const MyReportsScreen({
    super.key,
    required this.uid,
    required this.repository,
    required this.onOpenReport,
    this.refresh,
  });

  final String uid;
  final ReportRepository? repository;
  final ValueChanged<String> onOpenReport;

  /// Reloads from the first page, like pulling the list down.
  final Listenable? refresh;

  @override
  State<MyReportsScreen> createState() => _MyReportsScreenState();
}

class _MyReportsScreenState extends State<MyReportsScreen> {
  final _scroll = ScrollController(keepScrollOffset: false);
  final _query = TextEditingController();
  String? _status;
  _Order _order = _Order.newest;
  List<SavedReport> _reports = [];
  ReportCursor? _next;
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    widget.refresh?.addListener(_load);
    _load();
  }

  @override
  void didUpdateWidget(MyReportsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refresh != widget.refresh) {
      oldWidget.refresh?.removeListener(_load);
      widget.refresh?.addListener(_load);
    }
  }

  @override
  void dispose() {
    widget.refresh?.removeListener(_load);
    _query.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load({ReportCursor? after}) async {
    final repository = widget.repository;
    if (_loading || repository == null) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await repository.listOwn(widget.uid, after: after);
      if (!mounted) return;
      if (after == null && _scroll.hasClients) _scroll.jumpTo(0);
      setState(() {
        _reports = after == null
            ? page.reports
            : [..._reports, ...page.reports];
        _next = page.next;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = after == null
            ? 'Daftar laporan tidak dapat dimuat. Coba segarkan lagi.'
            : 'Laporan berikutnya tidak dapat dimuat. Coba lagi.';
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<SavedReport> get _shown {
    final needle = _query.text.trim().toLowerCase();
    return [
      for (final report in _reports)
        if ((_status == null || report.status == _status) &&
            '${report.category} ${report.description}'.toLowerCase().contains(
              needle,
            ))
          report,
    ]..sort(
      (a, b) => _order == _Order.newest
          ? b.createdAt.compareTo(a.createdAt)
          : a.createdAt.compareTo(b.createdAt),
    );
  }

  @override
  Widget build(BuildContext context) {
    final next = _next;
    final shown = _shown;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_loading)
          const LinearProgressIndicator(
            semanticsLabel: 'Memuat daftar laporan',
          ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _load,
            child: ListView.builder(
              key: const ValueKey('my-reports-list'),
              controller: _scroll,
              physics: const AlwaysScrollableScrollPhysics(),
              padding: pagePadding(
                context,
                const EdgeInsets.fromLTRB(0, 16, 0, 16),
              ),
              itemCount: 1 + shown.length + (next == null ? 0 : 1),
              itemBuilder: (context, index) {
                if (index == 0) return _controls(shown.length);
                if (index == shown.length + 1) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: OutlinedButton(
                        onPressed: _loading ? null : () => _load(after: next),
                        child: const Text('Muat lebih banyak'),
                      ),
                    ),
                  );
                }
                final report = shown[index - 1];
                return GuideTarget(
                  index == 1 ? 'aksi-row' : null,
                  key: ValueKey(report.id),
                  child: _ReportRow(
                    report: report,
                    onTap: () => widget.onOpenReport(report.id),
                  ),
                );
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _controls(int count) {
    final Widget content;
    if (widget.repository == null) {
      content = const NoticeBox(
        'Penyimpanan laporan belum dikonfigurasi. Ikuti petunjuk di README.',
        icon: Icons.settings_outlined,
      );
    } else if (_reports.isEmpty) {
      content = _loading || _error != null
          ? const SizedBox.shrink()
          : const EmptyState(
              icon: Icons.description_outlined,
              title: 'Belum ada laporan',
              text: 'Ketuk + untuk melaporkan sampah di sekitarmu.',
            );
    } else {
      content = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: GuideTarget(
              'aksi-search',
              child: SearchField(
                controller: _query,
                hint: 'Cari laporan',
                onChanged: () => setState(() {}),
              ),
            ),
          ),
          const SizedBox(height: 12),
          GuideTarget(
            'aksi-filter',
            child: PillRow(
              children: [
                for (final status in [
                  null,
                  reportedStatus,
                  actionInProgressStatus,
                  awaitingVerificationStatus,
                  cleanupRejectedStatus,
                  cleanupCompletedStatus,
                ])
                  FilterPill(
                    label: status ?? 'Semua',
                    dot: status == null
                        ? null
                        : ReresikPalette.of(context).statusDot(status),
                    selected: status == _status,
                    onTap: () => setState(() => _status = status),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  '$count${_next == null ? '' : '+'} laporan',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                SortMenu<_Order>(
                  value: _order,
                  values: _Order.values,
                  label: (order) => order.label,
                  onChanged: (order) => setState(() => _order = order),
                ),
              ],
            ),
          ),
          if (count == 0)
            EmptyState(
              icon: Icons.search,
              title: 'Tidak ada hasil',
              text: _next == null
                  ? 'Coba kata kunci atau status lain.'
                  : 'Coba kata kunci lain, atau muat laporan yang lebih lama.',
            ),
        ],
      );
    }
    final error = _error;
    if (error == null && _reports.isNotEmpty) return content;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (error != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: NoticeBox(error, icon: Icons.cloud_off_outlined),
          ),
        content,
      ],
    );
  }
}

class _ReportRow extends StatelessWidget {
  const _ReportRow({required this.report, required this.onTap});

  final SavedReport report;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = ReresikPalette.of(context);
    final rejected = report.status == cleanupRejectedStatus;
    return Semantics(
      button: true,
      child: InkWell(
        onTap: onTap,
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 20),
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: palette.outline)),
          ),
          child: Row(
            children: [
              // Private photos stay off lists: each one is a full download.
              IconTile(_categoryIcon(report.category), size: 56),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      report.category,
                      style: const TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (report.description.trim().isNotEmpty)
                      Text(
                        report.description,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: palette.mutedText,
                          fontSize: 13.5,
                        ),
                      ),
                    const SizedBox(height: 4),
                    DotLabel(
                      '${report.status} · ${formatRelative(report.createdAt)}',
                      color: palette.statusDot(report.status),
                      style: rejected
                          ? TextStyle(
                              color: palette.onSoftRed,
                              fontWeight: FontWeight.w500,
                            )
                          : null,
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right, color: palette.mutedText),
            ],
          ),
        ),
      ),
    );
  }

  static IconData _categoryIcon(String category) => switch (category) {
    'Organik' => Icons.eco_outlined,
    'Plastik' => Icons.shopping_bag_outlined,
    'Puing Bangunan' => Icons.construction_outlined,
    'Berbahaya' => Icons.warning_amber_outlined,
    _ => Icons.delete_outline,
  };
}
