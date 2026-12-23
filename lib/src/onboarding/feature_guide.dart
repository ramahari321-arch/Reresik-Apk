import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../ui/components.dart';
import '../ui/theme.dart';
import 'intro_setting.dart';

typedef GuideStep = ({String target, String title, String body});

/// Steps per screen. A step waits until its [GuideTarget] is on screen.
const Map<String, List<GuideStep>> featureGuides = {
  'beranda': [
    (
      target: 'bell',
      title: 'Notifikasi',
      body:
          'Kabar penting muncul di sini: bukti disetujui atau ditolak, '
          'undangan, dan jadwal kerja bakti.',
    ),
    (
      target: 'search',
      title: 'Cari aksi',
      body: 'Ketik wilayah, tanggal, atau target dana untuk menemukan aksi.',
    ),
    (
      target: 'filters',
      title: 'Saring sesuai minat',
      body: 'Tampilkan hanya kerja bakti, hanya galang dana, atau semuanya.',
    ),
    (
      target: 'event-card',
      title: 'Kartu kerja bakti',
      body: 'Ketuk kartu untuk melihat jadwal, kuota relawan, dan bergabung.',
    ),
    (
      target: 'map-btn',
      title: 'Lihat di peta',
      body: 'Buka peta untuk melihat sebaran titik laporanmu.',
    ),
    (
      target: 'nav-lapor',
      title: 'Buat laporan',
      body:
          'Lihat sampah menumpuk? Ketuk + untuk memotret dan menandai '
          'lokasinya.',
    ),
  ],
  'peta': [
    (
      target: 'map-view',
      title: 'Pin laporan',
      body:
          'Setiap pin adalah laporanmu, dan warna titiknya menunjukkan status. '
          'Ketuk pin untuk memilihnya.',
    ),
    (
      target: 'map-list',
      title: 'Geser kartu',
      body:
          'Geser untuk berpindah laporan, termasuk pin yang bertumpuk. '
          'Ketuk kartu untuk membuka detail.',
    ),
  ],
  'lapor': [
    (
      target: 'lapor-foto',
      title: 'Langkah 1 · Foto',
      body: 'Ambil foto langsung dari lokasi agar laporan tetap valid.',
    ),
    (
      target: 'lapor-lokasi',
      title: 'Langkah 2 · Lokasi',
      body:
          'Ambil GPS lalu konfirmasi. Titik boleh digeser maksimal 100 m '
          'kalau kurang pas.',
    ),
    (
      target: 'lapor-rincian',
      title: 'Langkah 3 · Rincian',
      body: 'Pilih kategori dan volume, lalu tulis deskripsi singkat.',
    ),
    (
      target: 'lapor-tinjau',
      title: 'Tinjau dan kirim',
      body: 'Periksa ringkasan sebelum mengirim. Kamu masih bisa mengubahnya.',
    ),
  ],
  'aksi': [
    (
      target: 'aksi-tabs',
      title: 'Semua kontribusimu',
      body: 'Laporan, aksi yang kamu ikuti, donasi, dan undangan ada di sini.',
    ),
    (
      target: 'aksi-search',
      title: 'Cari laporan',
      body: 'Temukan laporan lewat kategori atau deskripsi.',
    ),
    (
      target: 'aksi-filter',
      title: 'Saring status',
      body: 'Fokus ke laporan yang butuh tindakan, misalnya Bukti Ditolak.',
    ),
    (
      target: 'aksi-row',
      title: 'Buka laporan',
      body: 'Ketuk laporan untuk melihat progres dan langkah berikutnya.',
    ),
  ],
  'detail': [
    (
      target: 'detail-status',
      title: 'Progres laporan',
      body: 'Status berubah dari Dilaporkan sampai Selesai.',
    ),
    (
      target: 'detail-tindak',
      title: 'Tindak lanjut',
      body: 'Mulai kerja bakti atau galang dana langsung dari laporan ini.',
    ),
    (
      target: 'detail-bukti',
      title: 'Kirim bukti',
      body: 'Setelah dibersihkan, ambil foto sesudah di titik yang sama.',
    ),
  ],
  'admin': [
    (
      target: 'admin-tabs',
      title: 'Antrean dan pencairan',
      body: 'Tinjau bukti pembersihan, lalu catat pencairan simulasi kampanye.',
    ),
    (
      target: 'admin-card',
      title: 'Tinjau bukti',
      body: 'Bandingkan foto sebelum dan sesudah, lalu setujui atau tolak.',
    ),
  ],
  'profil': [
    (
      target: 'profil-tema',
      title: 'Tampilan',
      body: 'Pilih terang, gelap, atau ikuti pengaturan HP.',
    ),
    (
      target: 'profil-notif',
      title: 'Notifikasi push',
      body: 'Nyalakan agar tidak ketinggalan kabar laporan dan undangan.',
    ),
    (
      target: 'profil-panduan',
      title: 'Panduan',
      body: 'Lihat ulang panduan ini kapan saja dari sini.',
    ),
  ],
};

class _GuideScope extends InheritedWidget {
  const _GuideScope({required this.host, required super.child});

  final FeatureGuideState host;

  @override
  bool updateShouldNotify(_GuideScope oldWidget) => host != oldWidget.host;
}

/// Marks a widget a guide can highlight. Does nothing outside [FeatureGuide].
class GuideTarget extends StatefulWidget {
  const GuideTarget(this.id, {super.key, required this.child});

  /// Null keeps the subtree in place without offering it to a guide.
  final String? id;
  final Widget child;

  @override
  State<GuideTarget> createState() => _GuideTargetState();
}

class _GuideTargetState extends State<GuideTarget> {
  FeatureGuideState? _host;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final host = context
        .dependOnInheritedWidgetOfExactType<_GuideScope>()
        ?.host;
    if (host == _host) return;
    _host?._remove(widget.id, this);
    _host = host;
    host?._add(widget.id, this);
  }

  @override
  void didUpdateWidget(GuideTarget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.id == widget.id) return;
    _host?._remove(oldWidget.id, this);
    _host?._add(widget.id, this);
  }

  @override
  void dispose() {
    _host?._remove(widget.id, this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Spotlights unseen steps of the current screen one at a time.
class FeatureGuide extends StatefulWidget {
  const FeatureGuide({
    super.key,
    required this.setting,
    required this.guide,
    required this.child,
  });

  /// Null turns guides off.
  final IntroSetting? setting;

  /// Key in [featureGuides] for the visible screen, or null for none.
  final String? guide;
  final Widget child;

  @override
  State<FeatureGuide> createState() => FeatureGuideState();
}

class FeatureGuideState extends State<FeatureGuide>
    with WidgetsBindingObserver {
  final _targets = <String, _GuideTargetState>{};
  Timer? _timer;
  List<GuideStep> _steps = const [];
  int _index = 0;
  Rect? _rect;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.setting?.addListener(_schedule);
    _schedule();
  }

  @override
  void didUpdateWidget(FeatureGuide oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.setting != widget.setting) {
      oldWidget.setting?.removeListener(_schedule);
      widget.setting?.addListener(_schedule);
    }
    if (oldWidget.guide != widget.guide) {
      // Left before finishing, for example through a push: offer it again.
      _steps = const [];
      _rect = null;
      _schedule();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    widget.setting?.removeListener(_schedule);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeMetrics() {
    if (_steps.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
  }

  void _add(String? id, _GuideTargetState target) {
    if (id == null) return;
    _targets[id] = target;
    _schedule();
    if (_steps.isNotEmpty) _joinLate(id);
  }

  void _remove(String? id, _GuideTargetState target) {
    if (_targets[id] == target) _targets.remove(id);
  }

  Iterable<GuideStep> get _pending => [
    for (final step in featureGuides[widget.guide] ?? const <GuideStep>[])
      if (widget.setting?.isSeen(step.target) == false &&
          _targets.containsKey(step.target))
        step,
  ];

  /// Content that finished loading during the guide joins its later steps.
  void _joinLate(String id) {
    final order = featureGuides[widget.guide] ?? const <GuideStep>[];
    final at = order.indexWhere((step) => step.target == id);
    if (at < order.indexOf(_steps[_index]) ||
        _steps.any((step) => step.target == id) ||
        widget.setting?.isSeen(id) != false) {
      return;
    }
    // A target registers while the page builds, so repaint afterwards.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _steps.isEmpty || !_targets.containsKey(id)) return;
      setState(
        () => _steps = [
          for (final step in order)
            if (step.target == id || _steps.contains(step)) step,
        ],
      );
    });
  }

  /// Waits for loading content to settle before collecting the steps.
  void _schedule() {
    _timer?.cancel();
    if (_steps.isNotEmpty || _pending.isEmpty) return;
    _timer = Timer(const Duration(milliseconds: 700), () {
      if (!mounted || ModalRoute.of(context)?.isCurrent == false) return;
      final steps = _pending.toList();
      if (steps.isEmpty) return;
      FocusManager.instance.primaryFocus?.unfocus();
      _steps = steps;
      unawaited(_open(0));
    });
  }

  Future<void> _open(int index) async {
    if (index >= _steps.length) {
      dismiss();
      return;
    }
    final steps = _steps;
    final target = _targets[steps[index].target];
    if (target == null) return _open(index + 1);
    final context = target.context;
    if (Scrollable.maybeOf(context) != null) {
      await Scrollable.ensureVisible(
        context,
        alignment: .3,
        duration: MediaQuery.disableAnimationsOf(this.context)
            ? Duration.zero
            : const Duration(milliseconds: 250),
      );
    }
    if (!mounted || _steps.isEmpty) return;
    _index = index;
    _measure();
  }

  void _measure() {
    if (!mounted || _steps.isEmpty) return;
    final box = _targets[_steps[_index].target]?.context.findRenderObject();
    final host = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize || host is! RenderBox) {
      unawaited(_open(_index + 1));
      return;
    }
    setState(
      () => _rect = box.localToGlobal(Offset.zero, ancestor: host) & box.size,
    );
  }

  /// Ends the guide and remembers it. False when none is showing.
  bool dismiss() {
    if (_steps.isEmpty) return false;
    final shown = [for (final step in _steps) step.target];
    setState(() {
      _steps = const [];
      _rect = null;
    });
    unawaited(widget.setting?.markSeen(shown));
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final rect = _rect;
    final showing = rect != null && _steps.isNotEmpty;
    return _GuideScope(
      host: this,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ExcludeFocus(excluding: showing, child: widget.child),
          if (showing)
            BlockSemantics(
              child: _Spotlight(
                rect: rect.inflate(6),
                step: _steps[_index],
                index: _index,
                total: _steps.length,
                onSkip: dismiss,
                onNext: () => unawaited(_open(_index + 1)),
              ),
            ),
        ],
      ),
    );
  }
}

class _Spotlight extends StatelessWidget {
  const _Spotlight({
    required this.rect,
    required this.step,
    required this.index,
    required this.total,
    required this.onSkip,
    required this.onNext,
  });

  final Rect rect;
  final GuideStep step;
  final int index;
  final int total;
  final VoidCallback onSkip;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final palette = ReresikPalette.of(context);
    return PopScope(
      // The shell closes the guide on back.
      canPop: false,
      child: Material(
        type: MaterialType.transparency,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Nothing under the guide reacts while it is open.
            const ModalBarrier(dismissible: false),
            IgnorePointer(
              child: TweenAnimationBuilder<Rect?>(
                tween: RectTween(end: rect),
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 250),
                curve: Curves.easeOut,
                builder: (context, hole, _) =>
                    CustomPaint(painter: _HolePainter(hole ?? rect)),
              ),
            ),
            CustomSingleChildLayout(
              delegate: _CardPosition(rect, MediaQuery.paddingOf(context)),
              child: Semantics(
                scopesRoute: true,
                namesRoute: true,
                explicitChildNodes: true,
                label: step.title,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: palette.card,
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x73000000),
                        blurRadius: 32,
                        offset: Offset(0, 16),
                      ),
                    ],
                  ),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: SingleChildScrollView(
                            primary: false,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  'PANDUAN · ${index + 1}/$total',
                                  style: TextStyle(
                                    color: palette.onSoftGreen,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    letterSpacing: .5,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  step.title,
                                  style: TextStyle(
                                    color: palette.text,
                                    fontSize: 16,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  step.body,
                                  style: TextStyle(
                                    color: palette.mutedText,
                                    fontSize: 14,
                                    height: 1.45,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        MediaQuery.withClampedTextScaling(
                          maxScaleFactor: 1.3,
                          child: Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              TextButton(
                                style: TextButton.styleFrom(
                                  foregroundColor: palette.mutedText,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                  ),
                                ),
                                onPressed: onSkip,
                                child: const Text('Lewati'),
                              ),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  PageDots(count: total, page: index, size: 6),
                                  const SizedBox(width: 12),
                                  FilledButton(
                                    style: FilledButton.styleFrom(
                                      minimumSize: const Size(64, 40),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 16,
                                      ),
                                    ),
                                    onPressed: onNext,
                                    child: Text(
                                      index == total - 1
                                          ? 'Mengerti'
                                          : 'Lanjut',
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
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

class _HolePainter extends CustomPainter {
  const _HolePainter(this.hole);

  final Rect hole;

  @override
  void paint(Canvas canvas, Size size) {
    final frame = RRect.fromRectAndRadius(hole, const Radius.circular(16));
    canvas
      ..drawPath(
        Path()
          ..fillType = PathFillType.evenOdd
          ..addRect(Offset.zero & size)
          ..addRRect(frame),
        Paint()..color = const Color(0x9E080E0A),
      )
      ..drawRRect(
        frame,
        Paint()
          ..color = const Color(0xCCFFFFFF)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
  }

  @override
  bool shouldRepaint(_HolePainter oldDelegate) => hole != oldDelegate.hole;
}

/// Puts the card beside the highlighted widget, always inside the screen.
class _CardPosition extends SingleChildLayoutDelegate {
  const _CardPosition(this.rect, this.safe);

  final Rect rect;
  final EdgeInsets safe;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    final width = (constraints.maxWidth - 32).clamp(0.0, 440.0);
    return BoxConstraints(
      minWidth: width,
      maxWidth: width,
      maxHeight: (constraints.maxHeight - safe.vertical - 16).clamp(
        0.0,
        double.infinity,
      ),
    );
  }

  @override
  Offset getPositionForChild(Size size, Size child) {
    final below = rect.center.dy < size.height / 2;
    final top = safe.top + 8;
    final bottom = size.height - safe.bottom - 8 - child.height;
    final wanted = below ? rect.bottom + 12 : rect.top - 12 - child.height;
    return Offset(
      (size.width - child.width) / 2,
      bottom < top ? top : wanted.clamp(top, bottom),
    );
  }

  @override
  bool shouldRelayout(_CardPosition oldDelegate) =>
      rect != oldDelegate.rect || safe != oldDelegate.safe;
}
