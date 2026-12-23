import 'package:material_ui/material_ui.dart';

import 'report.dart';
import '../onboarding/feature_guide.dart';
import '../ui/components.dart';

class MyReportsScreen extends StatefulWidget {
  const MyReportsScreen({
    super.key,
    required this.uid,
    required this.repository,
    required this.onOpenReport,
    this.onOpenJoined,
    this.onOpenInvitations,
    this.onOpenDonations,
  });

  final String uid;
  final ReportRepository? repository;
  final ValueChanged<String> onOpenReport;
  final VoidCallback? onOpenJoined;
  final VoidCallback? onOpenInvitations;
  final VoidCallback? onOpenDonations;

  @override
  State<MyReportsScreen> createState() => _MyReportsScreenState();
}

class _MyReportsScreenState extends State<MyReportsScreen> {
  final _scroll = ScrollController(keepScrollOffset: false);
  List<SavedReport> _reports = [];
  ReportCursor? _next;
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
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

  @override
  Widget build(BuildContext context) {
    final next = _next;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 8),
          child: GuideTarget(
            'aksi-tabs',
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              children: [
                Text(
                  'Laporan Saya',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                if (widget.onOpenJoined case final open?)
                  OutlinedButton(
                    onPressed: open,
                    child: const Text('Aksi Diikuti'),
                  ),
                if (widget.onOpenDonations case final open?)
                  OutlinedButton(
                    onPressed: open,
                    child: const Text('Donasi Saya'),
                  ),
                if (widget.onOpenInvitations case final open?)
                  OutlinedButton(
                    onPressed: open,
                    child: const Text('Undangan'),
                  ),
                if (widget.repository != null)
                  TextButton(
                    onPressed: _loading ? null : _load,
                    child: const Text('Segarkan'),
                  ),
              ],
            ),
          ),
        ),
        if (_loading)
          const LinearProgressIndicator(
            semanticsLabel: 'Memuat daftar laporan',
          ),
        if (_error case final error?)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
            child: Semantics(liveRegion: true, child: Text(error)),
          ),
        Expanded(
          child: ListView.builder(
            key: const ValueKey('my-reports-list'),
            controller: _scroll,
            padding: pagePadding(
              context,
              const EdgeInsets.fromLTRB(24, 4, 24, 16),
            ),
            itemCount: _reports.isEmpty
                ? 1
                : _reports.length + (next == null ? 0 : 1),
            itemBuilder: (context, index) {
              if (widget.repository == null) {
                return const Text(
                  'Penyimpanan laporan belum dikonfigurasi. Ikuti petunjuk di README.',
                );
              }
              if (_reports.isEmpty) {
                return _loading || _error != null
                    ? const SizedBox.shrink()
                    : const Text('Belum ada laporan.');
              }
              if (index == _reports.length) {
                return Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: OutlinedButton(
                    onPressed: _loading ? null : () => _load(after: next),
                    child: const Text('Muat lebih banyak'),
                  ),
                );
              }
              final report = _reports[index];
              return GuideTarget(
                index == 0 ? 'aksi-row' : null,
                child: CardTile(
                  icon: Icons.description_outlined,
                  title: report.category,
                  subtitle:
                      '${report.status} · ${formatReportDate(report.createdAt)}',
                  onTap: () => widget.onOpenReport(report.id),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
