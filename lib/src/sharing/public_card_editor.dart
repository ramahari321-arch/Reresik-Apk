import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../ui/components.dart';
import '../ui/theme.dart';
import 'public_card.dart';

/// Lets the owner choose the title and whether the photo is public.
class PublicCardEditor extends StatefulWidget {
  const PublicCardEditor({
    super.key,
    required this.listingId,
    required this.kind,
    required this.audience,
    required this.loadPhoto,
  });

  final String listingId;
  final PublicCardKind kind;

  /// Who will see it, for the consent text.
  final String audience;

  /// Reads the owner's private photo. Only called when they switch it on.
  final Future<Uint8List> Function()? loadPhoto;

  @override
  State<PublicCardEditor> createState() => _PublicCardEditorState();
}

class _PublicCardEditorState extends State<PublicCardEditor> {
  final _title = TextEditingController();
  PublicCardRepository? _repository;
  PublicCard? _saved;
  Uint8List? _photo;
  bool _loaded = false;
  bool _busy = false;
  bool _validate = false;
  ({String text, NoticeTone tone})? _message;

  bool get _changed =>
      _title.text.trim() != (_saved?.title ?? '') || _photo != _saved?.photo;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final repository = PublicCardScope.of(context);
    if (repository == _repository) return;
    _repository = repository;
    unawaited(_load());
  }

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action, String failure) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await action();
    } catch (error) {
      debugPrint('Public card step failed: ${error.runtimeType}');
      if (mounted) _message = (text: failure, tone: NoticeTone.danger);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _load() => _run(() async {
    final repository = _repository;
    if (repository == null) return;
    final card = await repository.get(widget.listingId, fresh: true);
    if (!mounted) return;
    _saved = card;
    _photo = card?.photo;
    _title.text = card?.title ?? '';
    _loaded = true;
  }, 'Tampilan publik belum dapat dimuat.');

  Future<void> _togglePhoto(bool show) async {
    if (!show) {
      setState(() => _photo = null);
      return;
    }
    await _run(() async {
      final original = await widget.loadPhoto!();
      final small = await compute(shrinkPublicPhoto, original);
      if (small == null) throw StateError('Photo cannot be shrunk');
      if (mounted) _photo = small;
    }, 'Foto belum dapat disiapkan. Coba lagi.');
  }

  Future<void> _save() async {
    if (publicCardTitleError(_title.text) != null) {
      setState(() => _validate = true);
      return;
    }
    FocusScope.of(context).unfocus();
    final card = PublicCard(title: _title.text.trim(), photo: _photo);
    await _run(() async {
      await _repository!.save(widget.listingId, widget.kind, card);
      if (!mounted) return;
      _saved = card;
      _message = (
        text: card.photo == null
            ? 'Judul tersimpan. Foto tetap privat.'
            : 'Judul dan foto kini terlihat oleh ${widget.audience}.',
        tone: NoticeTone.success,
      );
    }, 'Belum tersimpan. Coba lagi.');
  }

  @override
  Widget build(BuildContext context) {
    if (_repository == null) return const SizedBox.shrink();
    final palette = ReresikPalette.of(context);
    final photo = _photo;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: palette.field,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: palette.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          const Text(
            'Tampilan kartu',
            style: TextStyle(fontWeight: FontWeight.w600),
          ),
          if (_busy)
            const LinearProgressIndicator(
              semanticsLabel: 'Memproses tampilan kartu',
            ),
          if (_message case final message?)
            NoticeBox(
              message.text,
              tone: message.tone,
              margin: EdgeInsets.zero,
            ),
          if (!_loaded && !_busy)
            OutlinedButton(
              onPressed: _load,
              child: const Text('Coba muat lagi'),
            ),
          if (_loaded) ...[
            TextField(
              controller: _title,
              enabled: !_busy,
              maxLength: publicCardTitleLimit,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: 'Judul',
                hintText: widget.kind == PublicCardKind.workParty
                    ? 'Contoh: Bersih Selokan Mataram'
                    : 'Contoh: Angkut sampah tepi Kali Code',
                errorText: _validate ? publicCardTitleError(_title.text) : null,
              ),
              onChanged: (_) => setState(() {}),
            ),
            if (widget.loadPhoto != null || photo != null)
              Material(
                type: MaterialType.transparency,
                child: SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Tampilkan foto laporan'),
                  subtitle: Text(
                    'Salinan kecil terlihat oleh ${widget.audience}. Foto '
                    'asli dan titik lokasinya tetap privat.',
                    style: TextStyle(color: palette.mutedText, fontSize: 12.5),
                  ),
                  value: photo != null,
                  onChanged: _busy || widget.loadPhoto == null && photo == null
                      ? null
                      : _togglePhoto,
                ),
              ),
            if (photo != null)
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: AspectRatio(
                  aspectRatio: 16 / 10,
                  child: PublicCardPhoto(photo, label: 'Pratinjau foto publik'),
                ),
              ),
            FilledButton(
              onPressed: _busy || !_changed ? null : _save,
              child: const Text('Simpan tampilan'),
            ),
          ],
        ],
      ),
    );
  }
}
