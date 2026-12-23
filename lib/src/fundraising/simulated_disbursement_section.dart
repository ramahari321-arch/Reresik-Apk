import 'package:material_ui/material_ui.dart';

import 'simulated_disbursement.dart';
import '../ui/format.dart';
import '../ui/components.dart';

class SimulatedDisbursementSection extends StatefulWidget {
  const SimulatedDisbursementSection({
    super.key,
    required this.reportId,
    required this.repository,
    this.adminUid,
  });

  final String reportId;
  final SimulatedDisbursementRepository repository;
  final String? adminUid;

  @override
  State<SimulatedDisbursementSection> createState() =>
      _SimulatedDisbursementSectionState();
}

class _SimulatedDisbursementSectionState
    extends State<SimulatedDisbursementSection> {
  SimulatedDisbursement? _record;
  bool _loading = false;
  bool _confirm = false;
  String? _error;
  int _revision = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(SimulatedDisbursementSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.reportId != widget.reportId ||
        oldWidget.repository != widget.repository ||
        oldWidget.adminUid != widget.adminUid) {
      _revision++;
      _loading = false;
      _record = null;
      _confirm = false;
      _load();
    }
  }

  Future<void> _load() async {
    if (_loading) return;
    final revision = ++_revision;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final record = await widget.repository.get(widget.reportId);
      if (mounted && revision == _revision) setState(() => _record = record);
    } catch (_) {
      if (mounted && revision == _revision) {
        setState(() => _error = 'Catatan simulasi belum dapat dimuat.');
      }
    } finally {
      if (mounted && revision == _revision) setState(() => _loading = false);
    }
  }

  Future<void> _recordNow() async {
    if (_loading || !_confirm || widget.adminUid == null) return;
    final revision = ++_revision;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final record = await widget.repository.record(
        widget.adminUid!,
        widget.reportId,
      );
      if (mounted && revision == _revision) {
        setState(() {
          _record = record;
          _confirm = false;
        });
      }
    } catch (_) {
      if (mounted && revision == _revision) {
        setState(
          () => _error = 'Pencatatan belum dikonfirmasi. Periksa server sebelum mengulang.',
        );
      }
    } finally {
      if (mounted && revision == _revision) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => SectionCard(
    icon: Icons.account_balance_outlined,
    title: 'Pencairan simulasi',
    children: [
      const Text(
        'Catatan administratif saja. Tidak ada uang, saldo, atau transfer nyata. Nominal hanya mencakup donasi simulasi sejak progres tersedia.',
      ),
      if (_loading) const LinearProgressIndicator(),
      if (_error case final error?)
        NoticeBox(error, tone: NoticeTone.danger, margin: EdgeInsets.zero),
      if (_record case final record?)
        Text(
          'Tercatat simulasi ${formatRupiah(record.amountRupiah)} · ${formatDateTime(record.createdAt.toLocal())}',
        ),
      if (!_loading && _record == null && _error == null)
        const Text('Belum ada catatan pencairan simulasi.'),
      OutlinedButton(
        onPressed: _loading ? null : _load,
        child: const Text('Periksa catatan simulasi'),
      ),
      if (widget.adminUid != null && _record == null) ...[
        if (_confirm)
          const Text(
            'Pastikan bukti kampanye sudah disetujui dan progres simulasi lebih dari nol. Ini bukan transfer.',
          ),
        FilledButton(
          onPressed: _loading
              ? null
              : _confirm
              ? _recordNow
              : () => setState(() => _confirm = true),
          child: Text(
            _confirm
                ? 'Konfirmasi catat pencairan simulasi'
                : 'Catat pencairan simulasi',
          ),
        ),
      ],
    ],
  );
}
