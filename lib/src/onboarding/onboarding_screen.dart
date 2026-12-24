import 'dart:async';

import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:material_ui/material_ui.dart';

import '../notification/push_service.dart';
import '../ui/components.dart';
import '../ui/theme.dart';

const _slides = [
  (
    photo: 'assets/photos/lahan-plastik.jpg',
    icon: Icons.photo_camera_outlined,
    title: 'Lapor sampah dalam semenit',
    body:
        'Foto tumpukan sampah, tandai titiknya lewat GPS, lalu kirim. '
        'Laporanmu langsung tercatat.',
  ),
  (
    photo: 'assets/photos/kerja-bakti.jpg',
    icon: Icons.groups_outlined,
    title: 'Gerakkan warga sekitar',
    body:
        'Buat atau gabung kerja bakti. Titik temu dibagikan ke relawan '
        'yang sudah bergabung.',
  ),
  (
    photo: 'assets/photos/sungai-sampah.jpg',
    icon: Icons.volunteer_activism_outlined,
    title: 'Galang dana bersama',
    body:
        'Kumpulkan biaya angkut dan alat kebersihan. Saat ini masih '
        'simulasi, tanpa uang nyata.',
  ),
  (
    photo: 'assets/photos/selokan-bersih.jpg',
    icon: Icons.check_circle_outline,
    title: 'Pantau sampai bersih',
    body:
        'Kirim foto sesudah sebagai bukti. Pengelola memverifikasi, lalu '
        'laporan ditandai selesai.',
  ),
  (
    photo: 'assets/photos/sungai-bersih.jpg',
    icon: Icons.notifications_outlined,
    title: 'Jangan lewatkan kabar penting',
    body:
        'Dapatkan notifikasi saat bukti disetujui atau ditolak, dan saat '
        'ada undangan kerja bakti.',
  ),
];

/// Photo introduction, shown once after the first login and again from Profil.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({
    super.key,
    required this.uid,
    required this.onDone,
    this.push,
    this.doneLabel = 'Mulai',
  });

  final String uid;
  final VoidCallback onDone;

  /// Offers the system permission on the last slide. Null where unsupported.
  final PushService? push;
  final String doneLabel;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  int _page = 0;
  bool _offerPush = false;
  bool _busy = false;

  bool get _last => _page == _slides.length - 1;

  @override
  void initState() {
    super.initState();
    if (widget.push case final push?) unawaited(_checkPush(push));
  }

  Future<void> _checkPush(PushService push) async {
    try {
      final allowed = await push.isAllowed();
      if (mounted) setState(() => _offerPush = !allowed);
    } catch (_) {
      // Without an answer there is nothing useful to offer.
    }
  }

  Future<void> _enablePush(PushService push) async {
    setState(() => _busy = true);
    try {
      if (await push.requestPermission()) {
        // Can wait on the network; the app is usable meanwhile.
        unawaited(push.register(widget.uid));
      }
    } catch (_) {
      // Refusing is fine: the notification page offers it again.
    }
    if (mounted) widget.onDone();
  }

  void _show(int page) =>
      setState(() => _page = page.clamp(0, _slides.length - 1));

  void _swiped(DragEndDetails details) {
    final speed = details.primaryVelocity ?? 0;
    if (speed.abs() > 200) _show(_page + (speed < 0 ? 1 : -1));
  }

  @override
  Widget build(BuildContext context) {
    final palette = ReresikPalette.of(context);
    return PopScope(
      // Back returns to the previous slide first.
      canPop: _page == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _show(_page - 1);
      },
      child: AnnotatedRegion(
        value: SystemUiOverlayStyle.light,
        child: Scaffold(
          backgroundColor: palette.card,
          body: GestureDetector(
            onHorizontalDragEnd: _swiped,
            child: LayoutBuilder(
              builder: (context, constraints) => SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: constraints.maxHeight),
                  child: IntrinsicHeight(
                    child: Column(
                      children: [
                        Expanded(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(minHeight: 220),
                            child: _photo(palette),
                          ),
                        ),
                        SafeArea(top: false, child: _content(palette)),
                      ],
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

  Widget _photo(ReresikPalette palette) => Stack(
    children: [
      Positioned.fill(
        child: AnimatedSwitcher(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 400),
          child: SizedBox.expand(
            key: ValueKey(_page),
            child: Image.asset(
              _slides[_page].photo,
              fit: BoxFit.cover,
              excludeFromSemantics: true,
            ),
          ),
        ),
      ),
      Positioned.fill(
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                const Color(0x73000000),
                const Color(0x00000000),
                palette.card.withValues(alpha: 0),
                palette.card,
              ],
              stops: const [0, .4, .5, 1],
            ),
          ),
        ),
      ),
      Positioned(
        top: 0,
        left: 20,
        right: 20,
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Row(
              children: [
                const Expanded(child: BrandMark()),
                if (!_last)
                  TextButton(
                    style: TextButton.styleFrom(
                      foregroundColor: Colors.white,
                      backgroundColor: const Color(0x66000000),
                      shape: const StadiumBorder(),
                    ),
                    onPressed: () => _show(_slides.length - 1),
                    child: const Text('Lewati'),
                  ),
              ],
            ),
          ),
        ),
      ),
      if (_last)
        const Positioned(
          left: 24,
          right: 24,
          bottom: 32,
          child: ExcludeSemantics(child: _SamplePush()),
        ),
    ],
  );

  Widget _content(ReresikPalette palette) {
    final slide = _slides[_page];
    final push = widget.push;
    return Center(
      heightFactor: 1,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: palette.softGreen,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Icon(slide.icon, size: 22, color: palette.onSoftGreen),
                ),
              ),
              const SizedBox(height: 16),
              Semantics(
                header: true,
                liveRegion: true,
                child: Text(
                  slide.title,
                  style: TextStyle(
                    color: palette.text,
                    fontSize: 24,
                    height: 1.2,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -.5,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 66),
                child: Text(
                  slide.body,
                  style: TextStyle(
                    color: palette.mutedText,
                    fontSize: 15,
                    height: 1.5,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              PageDots(count: _slides.length, page: _page),
              const SizedBox(height: 24),
              if (!_last)
                // Both buttons must fit side by side.
                MediaQuery.withClampedTextScaling(
                  maxScaleFactor: 1.3,
                  child: Row(
                    children: [
                      if (_page > 0) ...[
                        OutlinedButton(
                          style: largeButtonStyle,
                          onPressed: () => _show(_page - 1),
                          child: const Text('Kembali'),
                        ),
                        const SizedBox(width: 10),
                      ],
                      Expanded(
                        child: FilledButton(
                          style: largeButtonStyle,
                          onPressed: () => _show(_page + 1),
                          child: const Text('Lanjut'),
                        ),
                      ),
                    ],
                  ),
                )
              else if (_offerPush && push != null) ...[
                FilledButton.icon(
                  style: largeButtonStyle,
                  onPressed: _busy ? null : () => _enablePush(push),
                  icon: const Icon(Icons.notifications_outlined, size: 20),
                  label: const Text('Aktifkan notifikasi'),
                ),
                const SizedBox(height: 8),
                TextButton(
                  style: largeButtonStyle,
                  onPressed: _busy ? null : widget.onDone,
                  child: const Text('Nanti saja'),
                ),
              ] else
                FilledButton(
                  style: largeButtonStyle,
                  onPressed: _busy ? null : widget.onDone,
                  child: Text(widget.doneLabel),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Example of a push, only an illustration.
class _SamplePush extends StatelessWidget {
  const _SamplePush();

  @override
  Widget build(BuildContext context) {
    final palette = ReresikPalette.of(context);
    final muted = TextStyle(color: palette.mutedText, fontSize: 13);
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.2,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: palette.card.withValues(alpha: .94),
          borderRadius: BorderRadius.circular(20),
          boxShadow: const [
            BoxShadow(
              color: Color(0x40000000),
              blurRadius: 30,
              offset: Offset(0, 14),
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: palette.primary,
                  borderRadius: BorderRadius.circular(12),
                ),
                padding: const EdgeInsets.all(9),
                // Same silhouette as the status bar icon.
                child: Image.asset(
                  'assets/brand/logo.png',
                  color: palette.onPrimary,
                  excludeFromSemantics: true,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'RERESIK · sekarang',
                      style: muted.copyWith(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      'Laporanmu selesai',
                      style: TextStyle(
                        color: palette.text,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text('Bukti pembersihanmu disetujui.', style: muted),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
