import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:image/image.dart' show JpegDecoder;
import 'package:material_ui/material_ui.dart';

import '../sharing/report_sharing_section.dart';
import '../sharing/work_party_enrollment.dart';
import 'report.dart';
import 'report_cleanup_section.dart';
import 'report_work_party_section.dart';

class ReportDetailScreen extends StatefulWidget {
  const ReportDetailScreen({
    super.key,
    required this.uid,
    required this.reportId,
    required this.repository,
    this.evidenceServices,
    this.cleanupAttempt,
    this.sharing,
    this.enrollments,
  });

  final String uid;
  final String reportId;
  final ReportRepository repository;
  final ReportServices? evidenceServices;
  final CleanupEvidenceAttempt Function()? cleanupAttempt;
  final ReportSharingState Function()? sharing;
  final WorkPartyEnrollmentRepository? enrollments;

  @override
  State<ReportDetailScreen> createState() => _ReportDetailScreenState();
}

class _ReportDetailScreenState extends State<ReportDetailScreen> {
  SavedReport? _report;
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadReport();
  }

  Future<void> _loadReport() async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final report = await widget.repository.getOwn(
        widget.uid,
        widget.reportId,
      );
      if (!mounted) return;
      setState(() {
        _report = report?.action == null
            ? report
            : widget.cleanupAttempt?.call().result?.report ?? report;
        _loading = false;
        if (report == null) _error = 'Laporan tidak ditemukan.';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Detail laporan tidak dapat dimuat.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final report = _report;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_loading)
            const LinearProgressIndicator(
              semanticsLabel: 'Memuat detail laporan',
            ),
          if (_error case final error?) ...[
            Semantics(liveRegion: true, child: Text(error)),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: OutlinedButton(
                onPressed: _loadReport,
                child: const Text('Coba muat laporan lagi'),
              ),
            ),
          ],
          if (report != null) ...[
            Text(
              report.category,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Text('Status: ${report.status}'),
            Text('Volume: ${report.volume}'),
            Text('Dikirim: ${formatReportDate(context, report.createdAt)}'),
            Text('Waktu foto: ${formatReportDate(context, report.capturedAt)}'),
            const SizedBox(height: 8),
            Text('Deskripsi: ${report.description}'),
            const SizedBox(height: 8),
            Text('Lintang: ${report.location.latitude.toStringAsFixed(6)}'),
            Text('Bujur: ${report.location.longitude.toStringAsFixed(6)}'),
            ...reportGpsAccuracy(report.location),
            const SizedBox(height: 16),
            ReportWorkPartySection(
              key: ValueKey((widget.uid, widget.reportId, widget.repository)),
              report: report,
              uid: widget.uid,
              repository: widget.repository,
              onReport: (updated) => setState(() => _report = updated),
            ),
            if (widget.sharing != null &&
                (report.status == actionInProgressStatus ||
                    report.status == awaitingVerificationStatus))
              if (report.action case final action?) ...[
                const SizedBox(height: 8),
                ReportSharingSection(
                  state: widget.sharing!(),
                  action: action,
                  enrollments: widget.enrollments,
                  canManageSignups: report.status == actionInProgressStatus,
                ),
              ],
            if (widget.evidenceServices case final services?
                when report.action != null && widget.cleanupAttempt != null)
              ReportCleanupSection(
                report: report,
                uid: widget.uid,
                services: services,
                attempt: widget.cleanupAttempt!(),
                onReport: (updated) => setState(() => _report = updated),
              ),
            if (report.cleanupEvidence case final evidence?)
              _PrivateReportPhoto(
                key: ValueKey(evidence.photoPath),
                load: () =>
                    widget.repository.loadCleanupPhoto(widget.uid, report),
                name: 'foto sesudah',
                label: 'Foto sesudah pembersihan',
              ),
            const SizedBox(height: 16),
            _PrivateReportPhoto(
              key: ValueKey((report.id, report.photoPath)),
              load: () => widget.repository.loadPhoto(widget.uid, report),
              name: 'foto laporan',
              label: 'Foto sampah',
            ),
          ],
        ],
      ),
    );
  }
}

class _PrivateReportPhoto extends StatefulWidget {
  const _PrivateReportPhoto({
    super.key,
    required this.load,
    required this.name,
    required this.label,
  });

  final Future<Uint8List> Function() load;
  final String name;
  final String label;

  @override
  State<_PrivateReportPhoto> createState() => _PrivateReportPhotoState();
}

class _PrivateReportPhotoState extends State<_PrivateReportPhoto> {
  bool _loading = false;
  bool _failed = false;
  ui.Image? _photo;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _photo?.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final bytes = await widget.load();
      if (!mounted) return;
      final photo = await _decodePhoto(bytes);
      if (!mounted) {
        photo.dispose();
        return;
      }
      setState(() => _photo = photo);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<ui.Image> _decodePhoto(Uint8List bytes) async {
    const invalid = ReportFailure('Foto laporan tidak valid.');
    if (bytes.length < 4 ||
        bytes.length > reportPhotoByteLimit ||
        bytes[0] != 0xff ||
        bytes[1] != 0xd8 ||
        bytes[bytes.length - 2] != 0xff ||
        bytes.last != 0xd9) {
      throw invalid;
    }
    // Read dimensions before allocating pixels; encoded ImageDescriptor size
    // getters are unavailable on Flutter web.
    final dimensions = JpegDecoder().startDecode(bytes);
    if (dimensions == null ||
        dimensions.width > reportPhotoMaxDimension ||
        dimensions.height > reportPhotoMaxDimension) {
      throw invalid;
    }
    final codec = await ui.instantiateImageCodec(bytes);
    try {
      // Keep the decoded image local to this detail instead of ImageCache.
      return (await codec.getNextFrame()).image;
    } finally {
      codec.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return LinearProgressIndicator(semanticsLabel: 'Memuat ${widget.name}');
    }
    if (_failed) {
      final name = widget.name;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            liveRegion: true,
            child: Text(
              '${name[0].toUpperCase()}${name.substring(1)} tidak dapat dimuat.',
            ),
          ),
          OutlinedButton(
            onPressed: _load,
            child: Text(
              name == 'foto laporan'
                  ? 'Coba muat foto lagi'
                  : 'Coba muat $name lagi',
            ),
          ),
        ],
      );
    }
    return Semantics(
      image: true,
      label: widget.label,
      child: RawImage(image: _photo, height: 220, fit: BoxFit.contain),
    );
  }
}
