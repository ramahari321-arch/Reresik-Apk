import 'dart:async';
import 'dart:convert';

import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import 'report.dart';
import 'report_location_map.dart';
import '../onboarding/feature_guide.dart';
import '../ui/components.dart';
import '../ui/theme.dart';
import 'waste_category_icon.dart';

class ReportScreen extends StatefulWidget {
  const ReportScreen({
    super.key,
    required this.uid,
    required this.active,
    this.services,
    this.onViewReport,
  });

  final String uid;
  final bool active;
  final ReportServices? services;
  final ValueChanged<String>? onViewReport;

  @override
  State<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends State<ReportScreen>
    with WidgetsBindingObserver {
  final _description = TextEditingController();
  ReportCameraSession? _camera;
  ReportCameraSession? _capturingCamera;
  Future<void>? _closingCamera;
  ValueNotifier<bool>? _cancelCameraOpen;
  bool _cameraBusy = false;
  bool _picking = false;
  ReportPhoto? _photo;
  ReportLocation? _gpsFix;
  LatLng? _candidate;
  double _offsetFromGps = 0;
  bool _editingLocation = false;
  bool _confirmedLocation = false;
  bool _locating = false;
  WasteCategory? _category;
  WasteVolume? _volume;
  bool _validate = false;
  String? _cameraError;
  String? _locationError;
  String? _correctionWarning;
  ReportDraft? _review;
  String? _reportId;
  bool _submitUncertain = false;
  bool _submitting = false;
  String? _submittedId;
  String? _submitError;

  bool get _openingCamera => _cancelCameraOpen != null;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didUpdateWidget(ReportScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active && !widget.active) _discardCamera();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) return;
    // Android permission dialogs can interrupt focus during initialization.
    if (state == AppLifecycleState.inactive &&
        _camera == null &&
        _capturingCamera == null) {
      return;
    }
    setState(_discardCamera);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _discardCamera();
    _description.dispose();
    super.dispose();
  }

  void _discardCamera() {
    _cancelCameraOpen?.value = true;
    final camera = _camera ?? _capturingCamera;
    _camera = null;
    _capturingCamera = null;
    _cameraBusy = false;
    if (camera != null) _closingCamera = _closeCamera(camera);
  }

  Future<void> _closeCamera(ReportCameraSession camera) async {
    try {
      await camera.close();
    } catch (error) {
      debugPrint('Camera release failed: ${error.runtimeType}');
    }
  }

  Future<void> _openCamera() async {
    if (_openingCamera || _cameraBusy || _camera != null) return;
    final cancelled = ValueNotifier(false);
    final service = widget.services!.camera;
    setState(() {
      _cancelCameraOpen = cancelled;
      _cameraBusy = true;
      _cameraError = null;
    });
    try {
      await _closingCamera;
      _closingCamera = null;
      if (cancelled.value) return;
      final camera = await service.open(cancelled: cancelled);
      if (cancelled.value) {
        await _closeCamera(camera);
        return;
      }
      setState(() => _camera = camera);
    } catch (error) {
      if (mounted && !cancelled.value) {
        setState(() {
          _cameraError = _message(error, 'Kamera gagal dibuka. Coba lagi.');
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _cancelCameraOpen = null;
          if (!cancelled.value) _cameraBusy = false;
        });
      }
      cancelled.dispose();
    }
  }

  Future<void> _takePhoto() async {
    final camera = _camera;
    if (_cameraBusy || camera == null) return;
    setState(() {
      _camera = null;
      _capturingCamera = camera;
      _cameraBusy = true;
    });
    try {
      final photo = await camera.takePhoto();
      if (!mounted || _capturingCamera != camera) return;
      setState(() {
        _photo = photo;
        // An edited report with a new photo needs a new immutable Storage path.
        _reportId = null;
      });
    } catch (error) {
      if (mounted && _capturingCamera == camera) {
        setState(() {
          _cameraError = _message(error, 'Foto gagal diambil. Coba lagi.');
        });
      }
    } finally {
      if (mounted && _capturingCamera == camera) setState(_discardCamera);
    }
  }

  Future<void> _pickPhoto() async {
    if (_picking || _cameraBusy || _openingCamera || _camera != null) return;
    setState(() {
      _picking = true;
      _cameraError = null;
    });
    try {
      final photo = await widget.services!.gallery!.pick();
      if (!mounted || photo == null) return;
      setState(() {
        _photo = photo;
        _reportId = null; // A new photo needs a new immutable path.
      });
    } catch (error) {
      if (mounted) {
        setState(
          () => _cameraError = _message(error, 'Foto gagal dibuka. Coba lagi.'),
        );
      }
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  Future<void> _locate() async {
    if (_locating) return;
    setState(() {
      _clearLocation();
      _locating = true;
    });
    try {
      final location = await widget.services!.locator.locate();
      if (!mounted) return;
      if (!location.isValid) {
        throw const ReportFailure('Koordinat lokasi tidak valid. Coba lagi.');
      }
      setState(() {
        _gpsFix = location;
        _candidate = LatLng(location.latitude, location.longitude);
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _locationError = _message(error, 'Lokasi gagal diambil. Coba lagi.');
      });
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  void _clearLocation() {
    _gpsFix = null;
    _candidate = null;
    _offsetFromGps = 0;
    _confirmedLocation = false;
    _editingLocation = false;
    _locationError = null;
    _correctionWarning = null;
  }

  void _moveCandidate(LatLng point) {
    final gps = _gpsFix;
    if (!_editingLocation || gps == null) return;
    if (!isReportPointPlottable(point)) {
      setState(
        () => _correctionWarning = 'Titik tidak dapat ditampilkan di peta.',
      );
      return;
    }
    final anchor = LatLng(gps.latitude, gps.longitude);
    final distance = reportCorrectionDistance(anchor, point);
    setState(() {
      if (distance.isFinite && distance <= reportCorrectionLimit) {
        _candidate = point;
        _offsetFromGps = distance;
        _correctionWarning = null;
      } else {
        _correctionWarning = 'Titik harus dalam 100 m dari lokasi GPS.';
      }
    });
  }

  ReportLocation? get _candidateLocation {
    final gps = _gpsFix;
    final point = _candidate;
    if (gps == null || point == null) return null;
    return ReportLocation(point.latitude, point.longitude, gps.accuracy);
  }

  String _message(Object error, String fallback) =>
      error is ReportFailure ? error.message : fallback;

  String? get _descriptionError {
    final description = _description.text.trim();
    if (description.isEmpty) return 'Isi deskripsi sampah.';
    if (description.runes.length > reportDescriptionLimit ||
        utf8.encode(description).length > reportDescriptionByteLimit) {
      return 'Deskripsi maksimal $reportDescriptionLimit karakter.';
    }
    return null;
  }

  void _reviewReport() {
    final photo = _photo;
    final location = _confirmedLocation ? _candidateLocation : null;
    final category = _category;
    final volume = _volume;
    if (photo == null ||
        location == null ||
        category == null ||
        volume == null ||
        _descriptionError != null) {
      setState(() => _validate = true);
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _review = ReportDraft(
        photo: photo,
        location: location,
        category: category,
        volume: volume,
        description: _description.text.trim(),
      );
    });
  }

  Future<void> _submit(ReportDraft draft) async {
    if (_submitting || _submittedId != null) return;
    final repository = widget.services!.repository;
    setState(() {
      _submitting = true;
      _submitError = null;
    });
    try {
      final id = _reportId ??= repository.newId(widget.uid);
      await repository.submit(widget.uid, id, draft);
      if (!mounted) return;
      setState(() {
        _clearDraft();
        _submittedId = id;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        if (_reportId != null && error is! ReportRejection) {
          _submitUncertain = true;
        }
        _submitError = _submitUncertain
            ? 'Laporan belum dapat dikonfirmasi. Coba kirim lagi.'
            : _message(error, 'Laporan belum dapat dikirim. Coba lagi.');
      });
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  void _clearDraft() {
    _review = null;
    _photo = null;
    _clearLocation();
    _category = null;
    _volume = null;
    _description.clear();
    _validate = false;
    _cameraError = null;
    _reportId = null;
    _submitUncertain = false;
    _submitError = null;
  }

  @override
  Widget build(BuildContext context) {
    final review = _review;
    final submittedId = _submittedId;
    final onViewReport = widget.onViewReport;
    return SingleChildScrollView(
      key: ValueKey((submittedId, review != null)),
      primary: false,
      padding: pagePadding(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: widget.services == null
            ? [
                const NoticeBox(
                  'Penyimpanan laporan belum dikonfigurasi. Ikuti petunjuk di README.',
                  icon: Icons.settings_outlined,
                ),
              ]
            : submittedId != null
            ? [_sent(submittedId, onViewReport)]
            : review != null
            ? _buildReview(review)
            : _buildForm(),
      ),
    );
  }

  Widget _sent(String id, ValueChanged<String>? onViewReport) {
    final palette = ReresikPalette.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 32),
        Center(
          child: CircleAvatar(
            radius: 48,
            backgroundColor: palette.softGreen,
            child: Icon(
              Icons.check_circle_outline,
              size: 48,
              color: palette.onSoftGreen,
            ),
          ),
        ),
        const SizedBox(height: 24),
        Semantics(
          liveRegion: true,
          child: const Text(
            'Laporan berhasil dikirim.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Terima kasih! Pantau statusnya di Aksi Saya, atau langsung mulai '
          'kerja bakti dari laporan ini.',
          textAlign: TextAlign.center,
          style: TextStyle(color: palette.mutedText, height: 1.5),
        ),
        const SizedBox(height: 32),
        if (onViewReport != null) ...[
          FilledButton(
            style: largeButtonStyle,
            onPressed: () => onViewReport(id),
            child: const Text('Lihat laporan'),
          ),
          const SizedBox(height: 8),
        ],
        TextButton(
          style: largeButtonStyle,
          onPressed: () => setState(() => _submittedId = null),
          child: const Text('Buat laporan baru'),
        ),
      ],
    );
  }

  List<Widget> _buildForm() {
    final camera = _camera;
    final photo = _photo;
    final detailsReady =
        _category != null && _volume != null && _descriptionError == null;
    return [
      _StepCard(
        number: 1,
        title: 'Foto sampah',
        done: photo != null && camera == null,
        children: _buildPhoto(camera, photo),
      ),
      _StepCard(
        number: 2,
        title: 'Lokasi sampah',
        done: _confirmedLocation,
        children: _buildLocation(camera),
      ),
      GuideTarget(
        'lapor-rincian',
        child: _StepCard(
          number: 3,
          title: 'Rincian',
          done: detailsReady,
          children: _buildDetails(),
        ),
      ),
      if (_validate &&
          (photo == null || !_confirmedLocation || !detailsReady)) ...[
        _errorText('Lengkapi data laporan sebelum meninjau.'),
        const SizedBox(height: 12),
      ],
      GuideTarget(
        'lapor-tinjau',
        child: FilledButton(
          style: largeButtonStyle,
          onPressed: _cameraBusy || camera != null || _locating || _picking
              ? null
              : _reviewReport,
          child: const Text('Tinjau laporan'),
        ),
      ),
      const SizedBox(height: 12),
      Text(
        'Laporan hanya terlihat olehmu sampai aksinya dibagikan.',
        textAlign: TextAlign.center,
        style: TextStyle(
          color: ReresikPalette.of(context).mutedText,
          fontSize: 12.5,
        ),
      ),
    ];
  }

  List<Widget> _buildPhoto(ReportCameraSession? camera, ReportPhoto? photo) => [
    if (camera != null) ...[
      _preview(camera.preview()),
      FilledButton.icon(
        onPressed: _cameraBusy ? null : _takePhoto,
        icon: const Icon(Icons.camera, size: 20),
        label: const Text('Ambil foto'),
      ),
      TextButton(
        onPressed: () => setState(_discardCamera),
        child: const Text('Tutup kamera'),
      ),
    ] else ...[
      if (photo != null) ...[
        _photoPreview(photo),
        if (photo.fromGallery)
          Text(
            'Dari galeri · ${formatReportDate(photo.capturedAt)}',
            style: TextStyle(color: ReresikPalette.of(context).mutedText),
          ),
      ] else
        Text(
          widget.services!.gallery == null
              ? 'Ambil foto langsung di lokasi.'
              : 'Ambil foto langsung, atau pilih foto yang sudah ada.',
          style: TextStyle(color: ReresikPalette.of(context).mutedText),
        ),
      GuideTarget(
        'lapor-foto',
        child: OutlinedButton.icon(
          onPressed: _openingCamera || _cameraBusy || _locating || _picking
              ? null
              : _openCamera,
          icon: const Icon(Icons.photo_camera_outlined, size: 20),
          label: Text(photo == null ? 'Buka kamera' : 'Ambil ulang foto'),
        ),
      ),
      if (widget.services!.gallery != null)
        OutlinedButton.icon(
          onPressed: _openingCamera || _cameraBusy || _locating || _picking
              ? null
              : _pickPhoto,
          icon: const Icon(Icons.photo_library_outlined, size: 20),
          label: const Text('Pilih dari galeri'),
        ),
      if (_picking)
        const LinearProgressIndicator(semanticsLabel: 'Membuka galeri'),
      if (_cameraBusy) ...[
        const LinearProgressIndicator(semanticsLabel: 'Menyiapkan foto'),
        TextButton(
          onPressed: () => setState(_discardCamera),
          child: const Text('Tutup kamera'),
        ),
      ] else if (_openingCamera)
        const Text(
          'Tunggu kamera selesai ditutup. Jika dialog izin masih terbuka, selesaikan dialog itu.',
        ),
    ],
    if (_cameraError case final error?) _errorText(error),
    if (_validate && photo == null) _errorText('Ambil foto sampah.'),
  ];

  List<Widget> _buildDetails() => [
    const Text('Kategori', style: TextStyle(fontWeight: FontWeight.w500)),
    Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final category in WasteCategory.values)
          FilterPill(
            key: ValueKey(category),
            label: category.label,
            icon: wasteCategoryIcon(category.label),
            selected: category == _category,
            onTap: () => setState(() => _category = category),
          ),
      ],
    ),
    if (_validate && _category == null) _errorText('Pilih kategori sampah.'),
    const SizedBox(height: 2),
    const Text(
      'Perkiraan volume',
      style: TextStyle(fontWeight: FontWeight.w500),
    ),
    Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final (volume, hint) in const [
          (WasteVolume.small, '± 1 kantong'),
          (WasteVolume.medium, '± 1 gerobak'),
          (WasteVolume.large, '± 1 truk'),
        ])
          FilterPill(
            key: ValueKey(volume),
            label: volume.label,
            hint: hint,
            selected: volume == _volume,
            onTap: () => setState(() => _volume = volume),
          ),
      ],
    ),
    if (_validate && _volume == null) _errorText('Pilih volume sampah.'),
    const SizedBox(height: 2),
    TextField(
      controller: _description,
      decoration: InputDecoration(
        labelText: 'Deskripsi',
        hintText: 'Contoh: tumpukan plastik di tepi jalan',
        fillColor: ReresikPalette.of(context).field,
        errorText: _validate ? _descriptionError : null,
      ),
      minLines: 2,
      maxLines: 5,
      maxLength: reportDescriptionLimit,
      // Also marks the step as done.
      onChanged: (_) => setState(() {}),
    ),
  ];

  List<Widget> _buildLocation(ReportCameraSession? camera) {
    final gps = _gpsFix;
    final point = _candidate;
    final location = _candidateLocation;
    final busy = _locating || _cameraBusy || camera != null;
    final anchor = gps == null ? null : LatLng(gps.latitude, gps.longitude);
    final plottable = anchor != null && isReportPointPlottable(anchor);
    return [
      GuideTarget(
        'lapor-lokasi',
        child: OutlinedButton.icon(
          onPressed: busy ? null : _locate,
          icon: const Icon(Icons.my_location, size: 20),
          label: Text(
            gps == null ? 'Ambil lokasi GPS' : 'Ambil ulang lokasi GPS',
          ),
        ),
      ),
      if (_locating)
        const LinearProgressIndicator(semanticsLabel: 'Mengambil lokasi'),
      if (_locationError case final error?) _errorText(error),
      if (location != null && point != null) ...[
        NoticeBox(
          _confirmedLocation
              ? 'Lokasi dikonfirmasi'
              : 'Lokasi belum dikonfirmasi',
          tone: _confirmedLocation ? NoticeTone.success : NoticeTone.warning,
          margin: EdgeInsets.zero,
        ),
        _coordinates(location),
        if (plottable) ...[
          const Text('Batas penyesuaian titik 100 m dari GPS'),
          ReportLocationMap(
            anchor: anchor,
            point: point,
            onMove: _editingLocation && !busy ? _moveCandidate : null,
          ),
        ] else
          const Text(
            'Lokasi ini tidak dapat ditampilkan di peta. Gunakan koordinat GPS asli.',
          ),
        if (_correctionWarning case final warning?) _errorText(warning),
        if (_editingLocation) ...[
          const Text('Seret pin atau geser titik 5 m dengan tombol arah.'),
          Wrap(
            spacing: 8,
            children: [
              for (final (direction, bearing) in const [
                ('utara', 0),
                ('timur', 90),
                ('selatan', 180),
                ('barat', -90),
              ])
                OutlinedButton(
                  onPressed: busy
                      ? null
                      : () => _moveCandidate(
                          offsetReportPoint(point, 5, bearing),
                        ),
                  child: Text('Geser ke $direction 5 m'),
                ),
            ],
          ),
        ],
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            if (!_confirmedLocation)
              FilledButton(
                onPressed: busy
                    ? null
                    : () => setState(() {
                        _confirmedLocation = true;
                        _editingLocation = false;
                        _correctionWarning = null;
                      }),
                child: const Text('Gunakan lokasi'),
              ),
            if (plottable && !_editingLocation)
              OutlinedButton(
                onPressed: busy
                    ? null
                    : () => setState(() {
                        _editingLocation = true;
                        _confirmedLocation = false;
                      }),
                child: const Text('Sesuaikan titik'),
              ),
            if (_editingLocation)
              TextButton(
                onPressed: busy
                    ? null
                    : () => setState(() {
                        _candidate = anchor;
                        _offsetFromGps = 0;
                        _correctionWarning = null;
                      }),
                child: const Text('Kembalikan ke GPS'),
              ),
          ],
        ),
      ],
      if (_validate && !_confirmedLocation && !_locating)
        _errorText(
          gps == null
              ? 'Ambil lokasi GPS sampah.'
              : 'Konfirmasi lokasi dengan Gunakan lokasi.',
        ),
    ];
  }

  List<Widget> _buildReview(ReportDraft draft) => [
    Text('Tinjau laporan', style: Theme.of(context).textTheme.titleLarge),
    Text(
      'Periksa foto, koordinat, dan rincian sebelum mengirim.',
      style: TextStyle(color: ReresikPalette.of(context).mutedText),
    ),
    const SizedBox(height: 16),
    _photoPreview(draft.photo),
    const SizedBox(height: 12),
    InfoCard(
      rows: [
        InfoRow(
          wasteCategoryIcon(draft.category.label),
          'Kategori',
          draft.category.label,
        ),
        InfoRow(Icons.inventory_2_outlined, 'Volume', draft.volume.label),
        InfoRow(Icons.notes, 'Deskripsi', draft.description),
        if (draft.photo.fromGallery)
          InfoRow(
            Icons.photo_library_outlined,
            'Sumber foto',
            'Galeri · ${formatReportDate(draft.photo.capturedAt)}',
          ),
        InfoRow(
          Icons.location_on_outlined,
          'Sumber lokasi',
          _offsetFromGps == 0 ? 'GPS asli' : 'Titik disesuaikan',
        ),
        if (_offsetFromGps > 0)
          InfoRow(
            Icons.straighten,
            'Jarak dari GPS',
            '${_offsetFromGps.toStringAsFixed(1)} m',
          ),
      ],
      footer: _coordinates(draft.location),
    ),
    if (_submitError case final error?)
      NoticeBox(error, tone: NoticeTone.danger),
    if (_submitting) ...[
      const LinearProgressIndicator(semanticsLabel: 'Mengirim laporan'),
      const SizedBox(height: 12),
    ],
    FilledButton(
      style: largeButtonStyle,
      onPressed: _submitting ? null : () => _submit(draft),
      child: Text(_submitError == null ? 'Kirim laporan' : 'Coba kirim lagi'),
    ),
    if (!_submitUncertain && !_submitting) ...[
      const SizedBox(height: 8),
      OutlinedButton(
        style: largeButtonStyle,
        onPressed: () => setState(() {
          _review = null;
          _submitError = null;
        }),
        child: const Text('Ubah laporan'),
      ),
    ],
  ];

  Widget _preview(Widget content) => SizedBox(
    width: double.infinity,
    height: 220,
    child: Center(child: content),
  );

  Widget _photoPreview(ReportPhoto photo) => ClipRRect(
    borderRadius: BorderRadius.circular(12),
    child: Image.memory(
      photo.jpeg,
      height: 220,
      width: double.infinity,
      fit: BoxFit.cover,
      semanticLabel: 'Pratinjau foto sampah',
    ),
  );

  Widget _coordinates(ReportLocation location) => DefaultTextStyle.merge(
    style: TextStyle(
      color: ReresikPalette.of(context).mutedText,
      fontSize: 13,
      height: 1.4,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Lintang: ${location.latitude.toStringAsFixed(6)}'),
        Text('Bujur: ${location.longitude.toStringAsFixed(6)}'),
        ...reportGpsAccuracy(location),
      ],
    ),
  );

  Widget _errorText(String message) => Semantics(
    liveRegion: true,
    child: Text(
      message,
      style: TextStyle(color: Theme.of(context).colorScheme.error),
    ),
  );
}

/// One numbered part of the form.
class _StepCard extends StatelessWidget {
  const _StepCard({
    required this.number,
    required this.title,
    required this.done,
    required this.children,
  });

  final int number;
  final String title;
  final bool done;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final palette = ReresikPalette.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 10,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 13,
                  backgroundColor: done ? palette.primary : palette.field,
                  child: done
                      ? Icon(
                          Icons.check,
                          size: 16,
                          color: palette.onPrimary,
                          semanticLabel: 'Selesai',
                        )
                      : Text(
                          '$number',
                          textScaler: TextScaler.noScaling,
                          style: TextStyle(
                            color: palette.mutedText,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      title,
                      style: const TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            ...children,
          ],
        ),
      ),
    );
  }
}
