import 'dart:ui' as ui;

import 'package:firebase_core/firebase_core.dart';
import 'package:material_ui/material_ui.dart';

import '../fundraising/simulated_disbursement.dart';
import '../fundraising/simulated_disbursement_section.dart';

import 'cleanup_review.dart';
import 'decode_report_photo.dart';
import 'report.dart';
import 'report_photo_client.dart';
import '../ui/components.dart';
import '../onboarding/feature_guide.dart';
import '../onboarding/intro_setting.dart';
import '../ui/format.dart';
import '../ui/tab_strip.dart';
import '../ui/theme.dart';
import 'waste_category_icon.dart';
import '../ui/photo_viewer.dart';

class AdminCleanupScreen extends StatefulWidget {
  const AdminCleanupScreen({
    super.key,
    required this.uid,
    required this.reviews,
    this.disbursements,
    this.intro,
    required this.isCurrent,
    required this.onClose,
    required this.onDenied,
    required this.pendingDecision,
    required this.onPendingDecision,
  });

  final String uid;
  final CleanupReviewRepository reviews;
  final SimulatedDisbursementRepository? disbursements;
  final IntroSetting? intro;
  final bool Function() isCurrent;
  final VoidCallback onClose;
  final void Function({required bool reloadQueue}) onDenied;
  final ({PendingCleanup item, CleanupReviewIntent intent})? pendingDecision;
  final ValueChanged<({PendingCleanup item, CleanupReviewIntent intent})?>
  onPendingDecision;

  @override
  State<AdminCleanupScreen> createState() => _AdminCleanupScreenState();
}

class _AdminCleanupScreenState extends State<AdminCleanupScreen> {
  final _items = <String, PendingCleanup>{};
  final _note = TextEditingController();
  final _disbursementReport = TextEditingController();
  ReportCursor? _next;
  PendingCleanup? _selected;
  CleanupReviewIntent? _intent;
  ui.Image? _before;
  ui.Image? _after;
  bool _busy = false;
  bool _confirm = false;
  final _guide = GlobalKey<FeatureGuideState>();
  bool _showDisbursement = false;
  String? _selectedDisbursementId;
  String? _error;
  String? _notice;

  bool get _current => mounted && widget.isCurrent();
  bool get _photosReady => _before != null && _after != null;

  @override
  void initState() {
    super.initState();
    if (widget.pendingDecision case final pending?) {
      _selected = pending.item;
      _intent = pending.intent;
      _error = 'Hasil belum dikonfirmasi. Coba ulang keputusan yang sama.';
    } else {
      _loadQueue(reset: true);
    }
  }

  @override
  void dispose() {
    _before?.dispose();
    _after?.dispose();
    _note.dispose();
    _disbursementReport.dispose();
    super.dispose();
  }

  void _handleError(Object error, String fallback, {bool reloadQueue = false}) {
    if (!_current) return;
    if (error is ReportPhotoAccessDenied ||
        error is FirebaseException &&
            const {
              'permission-denied',
              'unauthorized',
              'unauthenticated',
            }.contains(error.code)) {
      widget.onDenied(reloadQueue: reloadQueue);
      return;
    }
    setState(() => _error = error is ReportFailure ? error.message : fallback);
  }

  Future<void> _loadQueue({required bool reset}) async {
    if (!_current || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
      if (reset) {
        _items.clear();
        _next = null;
      }
    });
    try {
      final page = await widget.reviews.listPendingCleanup(after: _next);
      if (!_current) return;
      setState(() {
        for (final item in page.items) {
          _items[item.report.id] = item;
        }
        _next = page.next;
      });
    } catch (error) {
      _handleError(error, 'Antrean tidak dapat dimuat.');
    } finally {
      if (_current) setState(() => _busy = false);
    }
  }

  Future<void> _open(PendingCleanup queued) async {
    if (!_current || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
      _notice = null;
    });
    var stale = false;
    try {
      final item = await widget.reviews.getPendingCleanup(queued.report.id);
      if (!_current) return;
      if (item == null ||
          item.report.cleanupEvidence?.photoPath !=
              queued.report.cleanupEvidence?.photoPath) {
        stale = true;
      } else {
        setState(() => _selected = item);
        if (item.ownerUid != widget.uid) await _loadPhotos(item);
      }
    } catch (error) {
      _handleError(
        error,
        'Detail bukti tidak dapat dimuat.',
        reloadQueue: true,
      );
    } finally {
      if (_current) setState(() => _busy = false);
    }
    if (stale && _current) {
      setState(
        () => _notice =
            'Percobaan bukti berubah. Pilih bukti dari antrean terbaru.',
      );
      await _loadQueue(reset: true);
    }
  }

  Future<void> _loadPhotos(PendingCleanup item) async {
    Future<void> load({required bool after}) async {
      if (after ? _after != null : _before != null) return;
      try {
        final bytes = await widget.reviews.loadReviewPhoto(
          widget.uid,
          item,
          after: after,
          isCurrent: () => _current && _selected == item,
        );
        if (!_current || _selected != item) return;
        final image = await decodeReportPhoto(bytes);
        if (!_current || _selected != item) {
          image.dispose();
          return;
        }
        setState(() {
          if (after) {
            _after = image;
          } else {
            _before = image;
          }
        });
      } catch (error) {
        _handleError(error, 'Foto tidak dapat dimuat.', reloadQueue: true);
      }
    }

    await Future.wait([load(after: false), load(after: true)]);
  }

  Future<void> _retryPhotos() async {
    final item = _selected;
    if (!_current || _busy || item == null || _intent != null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    await _loadPhotos(item);
    if (_current) setState(() => _busy = false);
  }

  void _backToQueue() {
    setState(() {
      _selected = null;
      _error = null;
      _intent = null;
      _confirm = false;
      _note.clear();
      _before?.dispose();
      _before = null;
      _after?.dispose();
      _after = null;
    });
  }

  Future<void> _decide([CleanupDecision? decision]) async {
    final item = _selected;
    if (!_current || _busy || item == null || item.ownerUid == widget.uid) {
      return;
    }
    if (_intent == null) {
      if (decision == null ||
          (decision == CleanupDecision.approved &&
              (!_photosReady || !_confirm))) {
        return;
      }
      try {
        _intent = CleanupReviewIntent(
          decision,
          decision == CleanupDecision.approved ? '' : _note.text,
        );
      } on ReportFailure catch (error) {
        _handleError(error, error.message);
        return;
      }
    }
    widget.onPendingDecision((item: item, intent: _intent!));
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final accepted = await widget.reviews.decideCleanup(
        widget.uid,
        item,
        _intent!,
        isCurrent: () => _current,
      );
      if (!_current) return;
      widget.onPendingDecision(null);
      _backToQueue();
      setState(
        () => _notice = accepted
            ? 'Keputusan dikonfirmasi.'
            : 'Bukti sudah berubah atau dinilai.',
      );
    } catch (error) {
      _handleError(
        error,
        'Hasil belum dikonfirmasi. Coba ulang keputusan yang sama.',
      );
    } finally {
      if (_current) setState(() => _busy = false);
    }
    if (_current && _selected == null) await _loadQueue(reset: true);
  }

  bool get _canGoBack => !_busy || (_intent == null && _selected == null);

  /// Leaves a decision the server never confirmed. If it did arrive, the queue
  /// no longer lists the report, and the server refuses a second decision.
  void _abandonDecision() {
    if (_busy || _intent == null) return;
    widget.onPendingDecision(null);
    _backToQueue();
    _loadQueue(reset: true);
  }

  void _back() {
    if (!_canGoBack) return;
    if (_intent != null) {
      _abandonDecision();
    } else if (_selected != null) {
      _backToQueue();
    } else {
      widget.onClose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final selected = _selected;
    return PopScope<Object?>(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop || (_guide.currentState?.dismiss() ?? false)) return;
        if (_current) _back();
      },
      child: FeatureGuide(
        key: _guide,
        setting: widget.intro,
        guide: selected == null && !_showDisbursement ? 'admin' : null,
        child: Scaffold(
          appBar: AppBar(
            title: HeaderTitle(
              selected == null ? 'Verifikasi pembersihan' : 'Tinjau bukti',
              subtitle: 'Admin · khusus pengelola',
            ),
            leading: IconButton(
              tooltip: 'Kembali',
              icon: const BackButtonIcon(),
              onPressed: _canGoBack ? _back : null,
            ),
            actions: [
              if (selected == null && !_showDisbursement)
                IconButton(
                  tooltip: 'Muat ulang antrean',
                  icon: const Icon(Icons.refresh),
                  onPressed: _busy ? null : () => _loadQueue(reset: true),
                ),
              const SizedBox(width: 8),
            ],
          ),
          body: SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (selected == null && widget.disbursements != null)
                  GuideTarget(
                    'admin-tabs',
                    child: TabStrip<bool>(
                      views: const [false, true],
                      label: (payout) => payout ? 'Pencairan' : 'Antrean',
                      badges: {
                        if (_items.isNotEmpty)
                          false: '${_items.length}${_next == null ? '' : '+'}',
                      },
                      selected: _showDisbursement,
                      onSelected: (payout) =>
                          setState(() => _showDisbursement = payout),
                    ),
                  ),
                if (_busy)
                  const LinearProgressIndicator(
                    semanticsLabel: 'Memproses verifikasi',
                  ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.all(20),
                    children: [
                      if (_error case final error?)
                        NoticeBox(error, tone: NoticeTone.danger),
                      if (_notice case final notice?) NoticeBox(notice),
                      if (selected != null)
                        ..._detail(context, selected)
                      else if (_showDisbursement &&
                          widget.disbursements != null)
                        ..._payout(widget.disbursements!)
                      else
                        ..._queue(),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _queue() => [
    if (!_busy && _items.isEmpty && _error == null)
      const EmptyState(
        icon: Icons.check_circle_outline,
        title: 'Antrean kosong',
        text: 'Tidak ada bukti menunggu verifikasi.',
      ),
    for (final (index, item) in _items.values.indexed)
      GuideTarget(
        index == 0 ? 'admin-card' : null,
        key: ValueKey(item.report.id),
        child: CardTile(
          icon: wasteCategoryIcon(item.report.category),
          title: '${item.report.category} · ${item.report.volume}',
          subtitle:
              '${item.report.fundraisingAction != null ? 'Kampanye dana simulasi · ' : 'Kerja bakti · '}${formatRelative(item.report.cleanupEvidence!.submittedAt)} · ${item.report.cleanupEvidence!.distanceMeters.toStringAsFixed(0)} m',
          onTap: _busy ? null : () => _open(item),
        ),
      ),
    if (_next != null)
      OutlinedButton(
        onPressed: _busy ? null : () => _loadQueue(reset: false),
        child: const Text('Muat lebih banyak'),
      ),
  ];

  List<Widget> _payout(SimulatedDisbursementRepository repository) => [
    const NoticeBox(
      'Masukkan ID laporan kampanye yang bukti pembersihannya telah disetujui. '
      'Pemilik laporan bisa menyalinnya dari halaman detail.',
    ),
    TextField(
      controller: _disbursementReport,
      decoration: const InputDecoration(labelText: 'ID laporan kampanye'),
      onSubmitted: (value) =>
          setState(() => _selectedDisbursementId = value.trim()),
    ),
    const SizedBox(height: 12),
    FilledButton(
      onPressed: () => setState(
        () => _selectedDisbursementId = _disbursementReport.text.trim(),
      ),
      child: const Text('Buka kampanye'),
    ),
    const SizedBox(height: 16),
    if (_selectedDisbursementId case final id? when id.isNotEmpty)
      SimulatedDisbursementSection(
        key: ValueKey(id),
        reportId: id,
        repository: repository,
        adminUid: widget.uid,
      ),
  ];

  static const _quickNotes = [
    'Foto kurang jelas.',
    'Sudut foto berbeda.',
    'Masih ada sampah tersisa.',
  ];

  List<Widget> _detail(BuildContext context, PendingCleanup item) {
    final evidence = item.report.cleanupEvidence!;
    final own = item.ownerUid == widget.uid;
    return [
      Text(
        '${item.report.category} · ${item.report.volume}',
        style: Theme.of(context).textTheme.titleLarge,
      ),
      const SizedBox(height: 12),
      SizedBox(
        height: 220,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            _photo('Foto sebelum', 'Sebelum', _before),
            _photo('Foto sesudah', 'Sesudah', _after),
          ],
        ),
      ),
      const SizedBox(height: 12),
      if (!_busy && !_photosReady && _intent == null && !own) ...[
        if (_before == null)
          const NoticeBox('Mengirim ulang bukti tidak mengganti foto sebelum.'),
        OutlinedButton(
          onPressed: _retryPhotos,
          child: const Text('Coba muat foto lagi'),
        ),
        const SizedBox(height: 12),
      ],
      InfoCard(
        rows: [
          InfoRow(Icons.notes, 'Laporan', item.report.description),
          InfoRow(
            Icons.schedule,
            'Bukti dikirim',
            formatReportDate(evidence.submittedAt),
          ),
          InfoRow(
            Icons.straighten,
            'Jarak menurut perangkat',
            '${evidence.distanceMeters.toStringAsFixed(1)} m',
          ),
          InfoRow(
            Icons.gps_fixed,
            'Akurasi GPS menurut perangkat',
            '±${evidence.accuracyMeters.toStringAsFixed(1)} m',
          ),
        ],
      ),
      if (evidence.distanceMeters > cleanupEvidenceSuitableDistance)
        const NoticeBox(
          'Jarak di luar batas (>50 m).',
          tone: NoticeTone.warning,
        ),
      if (item.report.photoFromGallery)
        const NoticeBox(
          'Foto sebelum dipilih dari galeri, bukan diambil di aplikasi.',
          tone: NoticeTone.warning,
        ),
      if (item.report.fundraisingAction != null)
        const NoticeBox(
          'Bukti kampanye dana simulasi. Persetujuan bukti bukan pencairan dana.',
        ),
      if (own)
        const NoticeBox(
          'Admin tidak dapat menilai laporan sendiri.',
          tone: NoticeTone.warning,
        )
      else
        SectionCard(
          icon: Icons.gavel_outlined,
          title: 'Keputusan',
          children: _decision(context),
        ),
    ];
  }

  List<Widget> _decision(BuildContext context) {
    if (_intent case final intent?) {
      return [
        Text(
          intent.decision == CleanupDecision.approved
              ? 'Keputusan: Setujui'
              : 'Keputusan: Tolak — ${intent.note}',
        ),
        if (!_busy) ...[
          FilledButton(
            onPressed: _decide,
            child: const Text('Coba ulang keputusan'),
          ),
          TextButton(
            onPressed: _abandonDecision,
            child: const Text('Kembali ke antrean'),
          ),
        ],
      ];
    }
    if (_confirm) {
      return [
        const Text(
          'Konfirmasi persetujuan bukti ini? Laporan akan ditandai Selesai.',
        ),
        FilledButton(
          onPressed: !_busy && _photosReady
              ? () => _decide(CleanupDecision.approved)
              : null,
          child: const Text('Konfirmasi persetujuan'),
        ),
        TextButton(
          onPressed: () => setState(() => _confirm = false),
          child: const Text('Batal'),
        ),
      ];
    }
    final danger = ReresikPalette.of(context).onSoftRed;
    return [
      FilledButton(
        onPressed: !_busy && _photosReady
            ? () => setState(() => _confirm = true)
            : null,
        child: const Text('Setujui'),
      ),
      const SizedBox(height: 2),
      const Text('Atau tolak dengan catatan untuk pelapor:'),
      TextField(
        controller: _note,
        enabled: !_busy,
        decoration: const InputDecoration(labelText: 'Catatan penolakan'),
        minLines: 1,
        maxLines: 3,
        onChanged: (_) => setState(() {}),
      ),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final note in _quickNotes)
            FilterPill(
              label: note,
              selected: _note.text == note,
              onTap: () {
                if (!_busy) setState(() => _note.text = note);
              },
            ),
        ],
      ),
      OutlinedButton(
        style: OutlinedButton.styleFrom(foregroundColor: danger),
        onPressed: _busy ? null : () => _decide(CleanupDecision.rejected),
        child: const Text('Tolak'),
      ),
    ];
  }

  Widget _photo(String label, String caption, ui.Image? image) => Expanded(
    child: ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: ColoredBox(
        color: ReresikPalette.of(context).field,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (image != null)
              ZoomablePhoto(image: image, label: label)
            else if (!_busy)
              const Center(
                child: Text(
                  'Foto belum tersedia.',
                  textAlign: TextAlign.center,
                ),
              ),
            Positioned(
              top: 8,
              left: 8,
              child: ExcludeSemantics(child: PhotoCaption(caption)),
            ),
          ],
        ),
      ),
    ),
  );
}
