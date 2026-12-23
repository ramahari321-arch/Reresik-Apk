import 'dart:async';

import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../ui/theme.dart';

/// Whether this device already finished or skipped the introduction.
class OnboardingSetting extends ValueNotifier<bool> {
  OnboardingSetting(super.value);

  static const storageKey = 'onboarding_done';

  /// Counts as done when storage fails, so it cannot return on every launch.
  static Future<OnboardingSetting> load() async {
    try {
      final stored = (await SharedPreferences.getInstance()).get(storageKey);
      return OnboardingSetting(stored == true);
    } catch (error) {
      debugPrint('Onboarding setting unavailable: ${error.runtimeType}');
      return OnboardingSetting(true);
    }
  }

  Future<void> finish() async {
    value = true;
    try {
      await (await SharedPreferences.getInstance()).setBool(storageKey, true);
    } catch (error) {
      debugPrint('Onboarding setting not saved: ${error.runtimeType}');
    }
  }
}

typedef _Slide = ({
  IconData icon,
  IconData left,
  IconData right,
  String title,
  String body,
});

const List<_Slide> _slides = [
  (
    icon: Icons.photo_camera_outlined,
    left: Icons.location_on_outlined,
    right: Icons.map_outlined,
    title: 'Laporkan sampah di sekitarmu',
    body:
        'Foto tumpukan sampahnya, ambil lokasi GPS, lalu kirim. '
        'Laporanmu bisa dilihat lagi di tab Peta.',
  ),
  (
    icon: Icons.groups_outlined,
    left: Icons.event_outlined,
    right: Icons.volunteer_activism_outlined,
    title: 'Bersihkan bareng-bareng',
    body:
        'Ajak orang lain kerja bakti, atau galang dana untuk biayanya. '
        'Donasi masih simulasi, jadi tidak memakai uang sungguhan.',
  ),
  (
    icon: Icons.verified_outlined,
    left: Icons.add_a_photo_outlined,
    right: Icons.notifications_outlined,
    title: 'Kirim bukti sampai selesai',
    body:
        'Setelah bersih, foto lagi tempatnya untuk diperiksa admin. '
        'Kalau ditolak, baca catatannya lalu kirim ulang.',
  ),
];

/// Three-slide introduction, shown once before login and again from Profil.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({
    super.key,
    required this.onDone,
    this.doneLabel = 'Mulai',
  });

  final VoidCallback onDone;
  final String doneLabel;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _pages = PageController();
  int _page = 0;

  bool get _last => _page == _slides.length - 1;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _show(int page) {
    if (MediaQuery.disableAnimationsOf(context)) {
      _pages.jumpToPage(page);
      return;
    }
    unawaited(
      _pages.animateToPage(
        page,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => PopScope(
    // Back returns to the previous slide first.
    canPop: _page == 0,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) _show(_page - 1);
    },
    child: AnnotatedRegion(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        body: Column(
          children: [
            Expanded(
              child: Stack(
                children: [
                  PageView.builder(
                    controller: _pages,
                    itemCount: _slides.length,
                    onPageChanged: (page) => setState(() => _page = page),
                    itemBuilder: (context, index) =>
                        _SlideView(slide: _slides[index]),
                  ),
                  if (!_last)
                    Positioned(
                      top: 0,
                      right: 8,
                      child: SafeArea(
                        child: TextButton(
                          style: TextButton.styleFrom(
                            foregroundColor: Colors.white,
                          ),
                          onPressed: widget.onDone,
                          child: const Text('Lewati'),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _Dots(page: _page),
                    const SizedBox(height: 20),
                    FilledButton(
                      onPressed: _last ? widget.onDone : () => _show(_page + 1),
                      child: Text(_last ? widget.doneLabel : 'Lanjut'),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _SlideView extends StatelessWidget {
  const _SlideView({required this.slide});

  final _Slide slide;

  @override
  Widget build(BuildContext context) {
    final palette = ReresikPalette.of(context);
    final text = Theme.of(context).textTheme;
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        child: Column(
          children: [
            Container(
              width: double.infinity,
              height: (constraints.maxHeight * .6).clamp(240.0, 480.0),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [palette.headerStart, palette.headerEnd],
                ),
                borderRadius: const BorderRadius.vertical(
                  bottom: Radius.circular(32),
                ),
              ),
              child: SafeArea(
                bottom: false,
                child: Center(child: _Illustration(slide: slide)),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 28, 24, 8),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Column(
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        slide.title,
                        textAlign: TextAlign.center,
                        style: text.titleLarge?.copyWith(
                          fontSize: 24,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      slide.body,
                      textAlign: TextAlign.center,
                      style: text.bodyLarge?.copyWith(
                        color: palette.mutedText,
                        height: 1.5,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Icons stand in for artwork until the final design is ready.
class _Illustration extends StatelessWidget {
  const _Illustration({required this.slide});

  final _Slide slide;

  @override
  Widget build(BuildContext context) {
    final palette = ReresikPalette.of(context);
    Widget badge(IconData icon) => Container(
      width: 60,
      height: 60,
      decoration: BoxDecoration(
        color: palette.card,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: palette.cardBorder),
        boxShadow: [
          BoxShadow(
            color: palette.shadow,
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Icon(icon, size: 28, color: palette.primary),
    );
    return SizedBox(
      width: 240,
      height: 180,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: 164,
            height: 164,
            decoration: BoxDecoration(
              color: palette.softGreen,
              shape: BoxShape.circle,
            ),
            child: Icon(slide.icon, size: 80, color: palette.onSoftGreen),
          ),
          Positioned(left: 8, bottom: 4, child: badge(slide.left)),
          Positioned(right: 8, top: 4, child: badge(slide.right)),
        ],
      ),
    );
  }
}

class _Dots extends StatelessWidget {
  const _Dots({required this.page});

  final int page;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Halaman ${page + 1} dari ${_slides.length}',
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var index = 0; index < _slides.length; index++)
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            margin: const EdgeInsets.symmetric(horizontal: 4),
            width: index == page ? 24 : 8,
            height: 8,
            decoration: BoxDecoration(
              color: index == page
                  ? ReresikPalette.leaf
                  : ReresikPalette.of(context).outline,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
      ],
    ),
  );
}
