import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:material_ui/material_ui.dart';

/// Photo that opens full screen when tapped.
class ZoomablePhoto extends StatelessWidget {
  const ZoomablePhoto({super.key, required this.image, required this.label});

  final ui.Image image;
  final String label;

  void _open(BuildContext context) => unawaited(
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        // The page below may drop its photo while this one is still open.
        builder: (_) => _PhotoViewer(image: image.clone(), label: label),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    button: true,
    label: label,
    onTapHint: 'perbesar',
    child: GestureDetector(
      onTap: () => _open(context),
      child: RawImage(image: image, fit: BoxFit.cover),
    ),
  );
}

class _PhotoViewer extends StatefulWidget {
  const _PhotoViewer({required this.image, required this.label});

  /// Owned by this page.
  final ui.Image image;
  final String label;

  @override
  State<_PhotoViewer> createState() => _PhotoViewerState();
}

class _PhotoViewerState extends State<_PhotoViewer> {
  @override
  void dispose() {
    widget.image.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnnotatedRegion(
    value: SystemUiOverlayStyle.light,
    child: Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          InteractiveViewer(
            maxScale: 6,
            child: Semantics(
              image: true,
              label: '${widget.label}, diperbesar',
              child: RawImage(image: widget.image, fit: BoxFit.contain),
            ),
          ),
          SafeArea(
            child: Align(
              alignment: AlignmentDirectional.topStart,
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: IconButton.filled(
                  style: IconButton.styleFrom(
                    backgroundColor: const Color(0x99000000),
                    foregroundColor: Colors.white,
                  ),
                  tooltip: 'Tutup foto',
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
