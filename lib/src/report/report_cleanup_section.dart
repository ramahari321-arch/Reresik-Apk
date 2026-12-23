import 'dart:async';
import 'dart:math' as math;

import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import 'report.dart';
import '../ui/components.dart';

/// Keep the same photo and attempt ID while navigating within the signed-in shell.
class CleanupEvidenceAttempt extends ChangeNotifier {
  CleanupEvidenceDraft? draft;
  CleanupEvidenceResult? result;
  String? message;
  bool submitting = false;
  bool attempted = false;
  bool _disposed = false;

  void review(CleanupEvidenceDraft? review) {
    if (attempted) return;
    draft = review;
    message = null;
    notifyListeners();
  }

  void observeReport(SavedReport report) {
    if (submitting) return;
    result = null;
    if (!attempted &&
        draft?.replacesPhotoPath != report.cleanupEvidence?.photoPath) {
      draft = null;
    }
  }

  void _accept(CleanupEvidenceResult confirmed) {
    result = confirmed;
    draft = null;
    attempted = false;
    message = confirmed.conflict
        ? 'Bukti lain sudah diterima. Bukti yang tersimpan ditampilkan.'
        : 'Bukti pembersihan dikirim.';
  }

  Future<void> submit(
    ReportRepository repository,
    String uid,
    String id,
  ) async {
    final review = draft;
    if (_disposed || submitting || review == null) return;
    submitting = true;
    attempted = true;
    message = null;
    notifyListeners();
    try {
      final confirmed = await repository.submitCleanupEvidence(uid, id, review);
      if (!_disposed) _accept(confirmed);
    } on CleanupEvidenceRejection catch (error) {
      attempted = false;
      message = error.message;
    } on ReportFailure catch (error) {
      message = error.message;
    } catch (_) {
      message = 'Hasil belum dikonfirmasi server. Coba kirim bukti yang sama.';
    } finally {
      submitting = false;
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

class ReportCleanupSection extends StatefulWidget {
  const ReportCleanupSection({
    super.key,
    required this.report,
    required this.services,
    required this.uid,
    required this.attempt,
    required this.onReport,
  });

  final SavedReport report;
  final ReportServices services;
  final String uid;
  final CleanupEvidenceAttempt attempt;
  final ValueChanged<SavedReport> onReport;

  @override
  State<ReportCleanupSection> createState() => _ReportCleanupSectionState();
}

class _ReportCleanupSectionState extends State<ReportCleanupSection>
    with WidgetsBindingObserver {
  ReportCameraSession? _camera;
  ReportCameraSession? _capturing;
  ValueNotifier<bool>? _cancelOpen;
  Timer? _scheduleTimer;
  bool _pairing = false;
  String? _error;

  CleanupEvidenceAttempt get _attempt => widget.attempt;
  bool get _due {
    final action = widget.report.action;
    if (action != null) return !action.scheduledAt.isAfter(DateTime.now());
    return widget.report.fundraisingAction != null &&
        widget.report.fundraisingListingId != null &&
        widget.report.fundraisingPublishedAt != null;
  }

  bool get _foreground =>
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _attempt.addListener(_onAttempt);
    _watchSchedule();
  }

  @override
  void didUpdateWidget(ReportCleanupSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    _watchSchedule();
  }

  void _watchSchedule() {
    _scheduleTimer?.cancel();
    if (_due || widget.report.cleanupEvidence != null) return;
    final action = widget.report.action;
    if (action == null) return;
    final remaining = action.scheduledAt.difference(DateTime.now());
    const day = Duration(days: 1);
    _scheduleTimer = Timer(remaining > day ? day : remaining, () {
      setState(() {});
      _watchSchedule();
    });
  }

  void _onAttempt() {
    if (_attempt.result case final result?) {
      _attempt.result = null;
      widget.onReport(result.report);
    }
    setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      setState(() {});
      _watchSchedule();
    } else if (state != AppLifecycleState.inactive ||
        _camera != null ||
        _pairing) {
      // Permission overlays may interrupt focus while preparing or opening.
      // Those futures recheck focus before starting or keeping the camera.
      setState(_discardCamera);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _attempt.removeListener(_onAttempt);
    _scheduleTimer?.cancel();
    _discardCamera();
    super.dispose();
  }

  void _discardCamera() {
    _cancelOpen?.value = true;
    final camera = _camera ?? _capturing;
    _camera = null;
    _capturing = null;
    if (camera != null) unawaited(_close(camera));
  }

  Future<void> _close(ReportCameraSession camera) async {
    try {
      await camera.close();
    } catch (error) {
      debugPrint('Camera release failed: ${error.runtimeType}');
    }
  }

  Future<void> _openCamera() async {
    if (!_foreground ||
        !_due ||
        _camera != null ||
        _cancelOpen != null ||
        _pairing) {
      return;
    }
    final cancelled = ValueNotifier(false);
    setState(() {
      _cancelOpen = cancelled;
      _error = null;
    });
    try {
      await widget.services.locator.prepareEvidenceLocation();
      if (cancelled.value || !mounted || !_foreground) return;
      final camera = await widget.services.camera.open(cancelled: cancelled);
      if (cancelled.value || !mounted || !_foreground) {
        await _close(camera);
        return;
      }
      setState(() => _camera = camera);
    } catch (error) {
      if (mounted && !cancelled.value) {
        setState(() => _error = _failure(error, 'Kamera gagal dibuka.'));
      }
    } finally {
      if (mounted) setState(() => _cancelOpen = null);
      cancelled.dispose();
    }
  }

  Future<void> _capture() async {
    final camera = _camera;
    if (camera == null || _pairing || !_foreground) return;
    setState(() {
      _camera = null;
      _capturing = camera;
      _pairing = true;
      _error = null;
    });
    try {
      final (photo, fix) = await (
        Future.sync(camera.takePhoto),
        Future.sync(widget.services.locator.locateFix),
      ).wait;
      if (!mounted || _capturing != camera) return;
      if (widget.report.cleanupRejection case final rejection?
          when photo.capturedAt.isBefore(rejection.decidedAt)) {
        throw const ReportFailure('Ambil foto baru setelah bukti ditolak.');
      }
      if (!fix.location.isValid ||
          fix.fixedAt.difference(photo.capturedAt).abs() >
              cleanupEvidenceFixWindow) {
        throw const ReportFailure(
          'GPS tidak cukup dekat dengan waktu foto (maksimal 20 detik). Ambil ulang foto.',
        );
      }
      final target = widget.report.location;
      final distance = const DistanceHaversine(roundResult: false)(
        LatLng(target.latitude, target.longitude),
        LatLng(fix.location.latitude, fix.location.longitude),
      );
      // Floating-point error at antipodes can make the Haversine library return NaN.
      final meters = distance.isNaN
          ? const DistanceHaversine().radius * math.pi
          : distance;
      _attempt.review(
        CleanupEvidenceDraft(
          attemptId: widget.services.repository.newEvidenceAttemptId(),
          photo: photo,
          distanceMeters: meters,
          accuracyMeters: fix.location.accuracy,
          replacesPhotoPath: widget.report.cleanupEvidence?.photoPath,
        ),
      );
    } on ParallelWaitError catch (error) {
      if (mounted && _capturing == camera) {
        setState(
          () => _error = _failure(
            error.errors.$1?.error ?? error.errors.$2?.error,
            'Foto dan GPS belum dapat dipasangkan. Ambil ulang foto.',
          ),
        );
      }
    } catch (error) {
      if (mounted && _capturing == camera) {
        setState(() => _error = _failure(error, 'Bukti gagal disiapkan.'));
      }
    } finally {
      if (mounted) {
        setState(() {
          _discardCamera();
          _pairing = false;
        });
      }
    }
  }

  String _failure(Object? error, String fallback) =>
      error is ReportFailure ? error.message : fallback;

  @override
  Widget build(BuildContext context) {
    final evidence = widget.report.cleanupEvidence;
    final draft = _attempt.draft;
    final rejection = widget.report.cleanupRejection;
    final canCapture = evidence == null || rejection != null;
    return SectionCard(
      icon: Icons.photo_camera_outlined,
      title: 'Bukti pembersihan',
      children: [
        if (_attempt.message case final message?)
          NoticeBox(message, margin: EdgeInsets.zero),
        if (_error case final error?)
          NoticeBox(error, tone: NoticeTone.danger, margin: EdgeInsets.zero),
        if (rejection != null)
          NoticeBox(
            'Catatan penolakan: ${rejection.note}',
            tone: NoticeTone.danger,
            margin: EdgeInsets.zero,
          ),
        if (evidence != null) ...[
          ..._distance(evidence.distanceMeters, evidence.accuracyMeters),
          InfoRow(
            Icons.photo_camera_outlined,
            'Foto sesudah',
            formatReportDate(evidence.capturedAt),
          ),
          InfoRow(
            Icons.schedule,
            'Bukti dikirim',
            formatReportDate(evidence.submittedAt),
          ),
        ],
        if (_attempt.submitting || _cancelOpen != null || _pairing)
          LinearProgressIndicator(
            semanticsLabel: _attempt.submitting
                ? 'Mengonfirmasi bukti di server'
                : _pairing
                ? 'Mengambil foto dan GPS'
                : 'Membuka kamera',
          )
        else if (draft != null && (canCapture || _attempt.attempted)) ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.memory(
              draft.photo.jpeg,
              height: 220,
              fit: BoxFit.cover,
              semanticLabel: 'Pratinjau foto sesudah',
            ),
          ),
          ..._distance(draft.distanceMeters, draft.accuracyMeters),
          FilledButton(
            onPressed: () => _attempt.submit(
              widget.services.repository,
              widget.uid,
              widget.report.id,
            ),
            child: Text(
              _attempt.attempted
                  ? 'Coba kirim ulang bukti'
                  : 'Kirim bukti pembersihan',
            ),
          ),
          if (!_attempt.attempted)
            TextButton(
              onPressed: () => _attempt.review(null),
              child: const Text('Ambil ulang bukti'),
            ),
        ] else if (!canCapture)
          const SizedBox.shrink()
        else if (_camera case final camera?) ...[
          SizedBox(height: 210, child: Center(child: camera.preview())),
          FilledButton(
            onPressed: _capture,
            child: const Text('Ambil foto sesudah'),
          ),
          TextButton(
            onPressed: () => setState(_discardCamera),
            child: const Text('Tutup kamera'),
          ),
        ] else if (_due) ...[
          const Text(
            'Ambil foto sesudah dan GPS di lokasi. Titik bukti tidak dapat digeser.',
          ),
          FilledButton.icon(
            onPressed: _foreground ? _openCamera : null,
            icon: const Icon(Icons.photo_camera_outlined, size: 20),
            label: const Text('Ambil bukti pembersihan'),
          ),
        ] else
          const NoticeBox(
            'Bukti dapat diambil setelah jadwal kerja bakti tiba.',
            icon: Icons.schedule,
            margin: EdgeInsets.zero,
          ),
      ],
    );
  }

  List<Widget> _distance(double meters, double accuracy) => [
    InfoRow(
      Icons.straighten,
      'Jarak dari titik laporan',
      '${meters.toStringAsFixed(1)} m',
    ),
    InfoRow(
      Icons.gps_fixed,
      'Akurasi GPS bukti',
      '±${accuracy.toStringAsFixed(1)} m',
    ),
    meters <= cleanupEvidenceSuitableDistance
        ? const NoticeBox(
            'Lokasi sesuai (≤50 m).',
            tone: NoticeTone.success,
            margin: EdgeInsets.zero,
          )
        : const NoticeBox(
            'Lokasi di luar batas (>50 m). Bukti tetap dapat dikirim.',
            tone: NoticeTone.warning,
            margin: EdgeInsets.zero,
          ),
  ];
}
