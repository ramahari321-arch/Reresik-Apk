import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:image/image.dart' as image;
import 'package:material_ui/material_ui.dart';

import '../report/decode_report_photo.dart';
import '../ui/theme.dart';

const publicCardTitleLimit = 80;
const publicCardPhotoByteLimit = 100000;
const _photoSide = 640;

enum PublicCardKind {
  workParty('kerja_bakti'),
  fundraising('galang_dana');

  const PublicCardKind(this.code);

  final String code;
}

/// What an owner chose to show with a shared listing.
@immutable
class PublicCard {
  const PublicCard({required this.title, this.photo});

  factory PublicCard.fromFields(Map<String, Object?> fields) {
    final title = fields['title'];
    final photo = fields['photo'];
    if (title is! String ||
        title.isEmpty ||
        (photo != null && photo is! Blob)) {
      throw const FormatException('Kartu publik tidak valid.');
    }
    return PublicCard(title: title, photo: (photo as Blob?)?.bytes);
  }

  final String title;

  /// Small copy without metadata. Null while the owner keeps it private.
  final Uint8List? photo;
}

String? publicCardTitleError(String value) {
  final title = value.trim();
  if (title.isEmpty) return 'Isi judul.';
  return title.runes.length > publicCardTitleLimit
      ? 'Judul maksimal $publicCardTitleLimit karakter.'
      : null;
}

/// Shrinks a private report photo for publication. The pixels are encoded
/// again, so no camera or location metadata is carried over.
Uint8List? shrinkPublicPhoto(Uint8List jpeg) {
  final decoded = image.decodeJpg(jpeg);
  if (decoded == null) return null;
  var photo = image.bakeOrientation(decoded);
  if (photo.width > _photoSide || photo.height > _photoSide) {
    photo = image.copyResize(
      photo,
      width: photo.width >= photo.height ? _photoSide : null,
      height: photo.height > photo.width ? _photoSide : null,
      interpolation: image.Interpolation.average,
    );
  }
  photo.exif = image.ExifData();
  for (final quality in [72, 55, 40, 25]) {
    final small = image.encodeJpg(photo, quality: quality);
    if (small.length <= publicCardPhotoByteLimit) return small;
  }
  return null;
}

abstract interface class PublicCardRepository {
  /// [fresh] skips the copy kept for scrolling lists.
  Future<PublicCard?> get(String listingId, {bool fresh = false});

  Future<void> save(String listingId, PublicCardKind kind, PublicCard card);
}

class FirebasePublicCardRepository implements PublicCardRepository {
  FirebasePublicCardRepository(this._firestore);

  final FirebaseFirestore _firestore;
  final _recent = <String, ({DateTime at, PublicCard? card})>{};

  static const _keep = Duration(minutes: 5);

  DocumentReference<Map<String, dynamic>> _card(String id) =>
      _firestore.collection('publicCards').doc(id);

  @override
  Future<PublicCard?> get(String listingId, {bool fresh = false}) async {
    final recent = _recent[listingId];
    if (!fresh &&
        recent != null &&
        DateTime.now().difference(recent.at) < _keep) {
      return recent.card;
    }
    final fields = (await _card(
      listingId,
    ).get(const GetOptions(source: Source.server))).data();
    final card = fields == null ? null : PublicCard.fromFields(fields);
    _recent[listingId] = (at: DateTime.now(), card: card);
    return card;
  }

  @override
  Future<void> save(
    String listingId,
    PublicCardKind kind,
    PublicCard card,
  ) async {
    _recent.remove(listingId);
    // Replaces the document, so leaving the photo out also deletes it.
    await _card(listingId).set({
      'kind': kind.code,
      'title': card.title.trim(),
      if (card.photo case final photo?) 'photo': Blob(photo),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }
}

/// Makes the cards available to every page. Without it, pages show no titles.
class PublicCardScope extends InheritedWidget {
  const PublicCardScope({
    super.key,
    required this.repository,
    required super.child,
  });

  final PublicCardRepository? repository;

  static PublicCardRepository? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PublicCardScope>()?.repository;

  @override
  bool updateShouldNotify(PublicCardScope oldWidget) =>
      repository != oldWidget.repository;
}

/// Loads one card. The page works the same when it is missing or fails.
class PublicCardBuilder extends StatefulWidget {
  const PublicCardBuilder({
    super.key,
    required this.listingId,
    required this.builder,
  });

  final String listingId;
  final Widget Function(BuildContext context, PublicCard? card) builder;

  @override
  State<PublicCardBuilder> createState() => _PublicCardBuilderState();
}

class _PublicCardBuilderState extends State<PublicCardBuilder> {
  PublicCardRepository? _repository;
  PublicCard? _card;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final repository = PublicCardScope.of(context);
    if (repository == _repository) return;
    _repository = repository;
    _load();
  }

  @override
  void didUpdateWidget(PublicCardBuilder oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.listingId != widget.listingId) {
      _card = null;
      _load();
    }
  }

  Future<void> _load() async {
    final id = widget.listingId;
    try {
      final card = await _repository?.get(id);
      if (mounted && id == widget.listingId) setState(() => _card = card);
    } catch (error) {
      debugPrint('Public card unavailable: ${error.runtimeType}');
    }
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _card);
}

/// Photo of a public card. Another account supplied the bytes, so they get the
/// same checks as a report photo before any pixels are allocated.
class PublicCardPhoto extends StatefulWidget {
  const PublicCardPhoto(this.bytes, {super.key, required this.label});

  final Uint8List bytes;
  final String label;

  @override
  State<PublicCardPhoto> createState() => _PublicCardPhotoState();
}

class _PublicCardPhotoState extends State<PublicCardPhoto> {
  ui.Image? _image;

  @override
  void initState() {
    super.initState();
    _decode();
  }

  @override
  void didUpdateWidget(PublicCardPhoto oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.bytes != widget.bytes) _decode();
  }

  @override
  void dispose() {
    _image?.dispose();
    super.dispose();
  }

  Future<void> _decode() async {
    final bytes = widget.bytes;
    try {
      final decoded = await decodeReportPhoto(bytes);
      if (!mounted || bytes != widget.bytes) {
        decoded.dispose();
        return;
      }
      setState(() {
        _image?.dispose();
        _image = decoded;
      });
    } catch (error) {
      debugPrint('Public photo unreadable: ${error.runtimeType}');
    }
  }

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: ReresikPalette.of(context).field,
    child: _image == null
        ? const SizedBox.expand()
        : Semantics(
            image: true,
            label: widget.label,
            child: SizedBox.expand(
              child: RawImage(image: _image, fit: BoxFit.cover),
            ),
          ),
  );
}

/// Rounded photo at the top of a listing page.
class PublicCardHero extends StatelessWidget {
  const PublicCardHero(this.photo, {super.key});

  final Uint8List photo;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: SizedBox(
        height: (constraints.maxWidth * .6).clamp(160.0, 320.0),
        child: PublicCardPhoto(photo, label: 'Foto lokasi'),
      ),
    ),
  );
}
