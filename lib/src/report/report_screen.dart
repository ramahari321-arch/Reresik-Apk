import 'dart:async';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import 'report.dart';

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
  ReportPhoto? _photo;
  ReportLocation? _location;
  bool _locating = false;
  WasteCategory? _category;
  WasteVolume? _volume;
  bool _validate = false;
  String? _cameraError;
  String? _locationError;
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

  Future<void> _locate() async {
    if (_locating) return;
    setState(() {
      _locating = true;
      _locationError = null;
    });
    try {
      final location = await widget.services!.locator.locate();
      if (!mounted) return;
      setState(() => _location = location);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _locationError = _message(error, 'Lokasi gagal diambil. Coba lagi.');
      });
    } finally {
      if (mounted) setState(() => _locating = false);
    }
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
    final location = _location;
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
    _location = null;
    _category = null;
    _volume = null;
    _description.clear();
    _validate = false;
    _cameraError = null;
    _locationError = null;
    _reportId = null;
    _submitUncertain = false;
    _submitError = null;
  }

  Future<void> _leaveUncertainReport() async {
    final discard = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Tinggalkan laporan?'),
        content: const Text(
          'Laporan mungkin sudah tersimpan. Membuang draf tidak membatalkan pengiriman. '
          'Mengirim laporan baru untuk kejadian yang sama bisa membuat duplikat. '
          'Coba kirim lagi dari draf ini untuk memastikan.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Kembali'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Buang draf'),
          ),
        ],
      ),
    );
    if (mounted && discard == true) setState(_clearDraft);
  }

  @override
  Widget build(BuildContext context) {
    final review = _review;
    final submittedId = _submittedId;
    final onViewReport = widget.onViewReport;
    return SingleChildScrollView(
      key: ValueKey((submittedId, review != null)),
      primary: false,
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: widget.services == null
            ? [
                const Text(
                  'Penyimpanan laporan belum dikonfigurasi. Ikuti petunjuk di README.',
                ),
              ]
            : submittedId != null
            ? [
                Semantics(
                  liveRegion: true,
                  child: const Text('Laporan berhasil dikirim.'),
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  children: [
                    FilledButton(
                      onPressed: () => setState(() => _submittedId = null),
                      child: const Text('Buat laporan baru'),
                    ),
                    if (onViewReport != null)
                      OutlinedButton(
                        onPressed: () => onViewReport(submittedId),
                        child: const Text('Lihat laporan'),
                      ),
                  ],
                ),
              ]
            : review != null
            ? _buildReview(review)
            : _buildForm(),
      ),
    );
  }

  List<Widget> _buildForm() {
    final camera = _camera;
    final photo = _photo;
    final location = _location;
    return [
      Text('Foto sampah', style: Theme.of(context).textTheme.titleMedium),
      const SizedBox(height: 8),
      if (camera != null) ...[
        _preview(camera.preview()),
        Wrap(
          spacing: 12,
          children: [
            FilledButton(
              onPressed: _cameraBusy ? null : _takePhoto,
              child: const Text('Ambil foto'),
            ),
            TextButton(
              onPressed: () => setState(_discardCamera),
              child: const Text('Tutup kamera'),
            ),
          ],
        ),
      ] else ...[
        if (photo != null) _photoPreview(photo),
        OutlinedButton(
          onPressed: _openingCamera || _cameraBusy || _locating
              ? null
              : _openCamera,
          child: Text(photo == null ? 'Buka kamera' : 'Ambil ulang foto'),
        ),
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
      const SizedBox(height: 16),
      Text('Lokasi sampah', style: Theme.of(context).textTheme.titleMedium),
      if (location != null) _coordinates(location),
      OutlinedButton(
        onPressed: _locating || _cameraBusy || camera != null ? null : _locate,
        child: Text(
          location == null ? 'Ambil lokasi GPS' : 'Ambil ulang lokasi GPS',
        ),
      ),
      if (_locating)
        const LinearProgressIndicator(semanticsLabel: 'Mengambil lokasi'),
      if (_locationError case final error?) _errorText(error),
      if (_validate && location == null) _errorText('Ambil lokasi GPS sampah.'),
      const SizedBox(height: 16),
      DropdownButtonFormField<WasteCategory>(
        initialValue: _category,
        isExpanded: true,
        decoration: InputDecoration(
          labelText: 'Kategori',
          errorText: _validate && _category == null
              ? 'Pilih kategori sampah.'
              : null,
        ),
        items: [
          for (final category in WasteCategory.values)
            DropdownMenuItem(value: category, child: Text(category.label)),
        ],
        onChanged: (value) => setState(() => _category = value),
      ),
      const SizedBox(height: 16),
      DropdownButtonFormField<WasteVolume>(
        initialValue: _volume,
        isExpanded: true,
        decoration: InputDecoration(
          labelText: 'Volume',
          errorText: _validate && _volume == null
              ? 'Pilih volume sampah.'
              : null,
        ),
        items: [
          for (final volume in WasteVolume.values)
            DropdownMenuItem(value: volume, child: Text(volume.label)),
        ],
        onChanged: (value) => setState(() => _volume = value),
      ),
      const SizedBox(height: 16),
      TextField(
        controller: _description,
        decoration: InputDecoration(
          labelText: 'Deskripsi',
          errorText: _validate ? _descriptionError : null,
        ),
        minLines: 2,
        maxLines: 5,
        maxLength: reportDescriptionLimit,
        onChanged: (_) {
          if (_validate) setState(() {});
        },
      ),
      const SizedBox(height: 16),
      if (_validate &&
          (photo == null ||
              location == null ||
              _category == null ||
              _volume == null ||
              _descriptionError != null))
        _errorText('Lengkapi data laporan sebelum meninjau.'),
      FilledButton(
        onPressed: _cameraBusy || camera != null || _locating
            ? null
            : _reviewReport,
        child: const Text('Tinjau laporan'),
      ),
    ];
  }

  List<Widget> _buildReview(ReportDraft draft) => [
    Text('Tinjau laporan', style: Theme.of(context).textTheme.titleLarge),
    const Text('Periksa foto, koordinat, dan rincian sebelum mengirim.'),
    const SizedBox(height: 12),
    _photoPreview(draft.photo),
    _coordinates(draft.location),
    const SizedBox(height: 12),
    Text('Kategori: ${draft.category.label}'),
    Text('Volume: ${draft.volume.label}'),
    Text('Deskripsi: ${draft.description}'),
    const SizedBox(height: 16),
    if (_submitError case final error?) _errorText(error),
    if (_submitting)
      const LinearProgressIndicator(semanticsLabel: 'Mengirim laporan'),
    Wrap(
      spacing: 12,
      children: [
        FilledButton(
          onPressed: _submitting ? null : () => _submit(draft),
          child: Text(
            _submitError == null ? 'Kirim laporan' : 'Coba kirim lagi',
          ),
        ),
        if (!_submitUncertain && !_submitting)
          OutlinedButton(
            onPressed: () => setState(() {
              _review = null;
              _submitError = null;
            }),
            child: const Text('Ubah laporan'),
          ),
        if (_submitUncertain && !_submitting)
          TextButton(
            onPressed: _leaveUncertainReport,
            child: const Text('Tinggalkan laporan'),
          ),
      ],
    ),
  ];

  Widget _preview(Widget content) => SizedBox(
    width: double.infinity,
    height: 220,
    child: Center(child: content),
  );

  Widget _photoPreview(ReportPhoto photo) => _preview(
    Image.memory(photo.jpeg, semanticLabel: 'Pratinjau foto sampah'),
  );

  Widget _coordinates(ReportLocation location) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text('Lintang: ${location.latitude.toStringAsFixed(6)}'),
      Text('Bujur: ${location.longitude.toStringAsFixed(6)}'),
      Text('Akurasi: ±${location.accuracy.toStringAsFixed(1)} m'),
    ],
  );

  Widget _errorText(String message) => Semantics(
    liveRegion: true,
    child: Text(
      message,
      style: TextStyle(color: Theme.of(context).colorScheme.error),
    ),
  );
}
