import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:image/image.dart' show JpegDecoder;
import 'package:material_ui/material_ui.dart';

import '../sharing/report_sharing_section.dart';
import '../sharing/work_party_enrollment.dart';
import 'report.dart';
import 'report_work_party_section.dart';

class ReportDetailScreen extends StatefulWidget {
  const ReportDetailScreen({
    super.key,
    required this.uid,
    required this.reportId,
    required this.repository,
    this.sharing,
    this.enrollments,
  });

  final String uid;
  final String reportId;
  final ReportRepository repository;
  final ReportSharingState Function()? sharing;
  final WorkPartyEnrollmentRepository? enrollments;

  @override
  State<ReportDetailScreen> createState() => _ReportDetailScreenState();
}

class _ReportDetailScreenState extends State<ReportDetailScreen> {
  SavedReport? _report;
  bool _loading = false;
  String? _error;
  bool _loadingPhoto = false;
  bool _photoFailed = false;
  ui.Image? _photo;

  @override
  void initState() {
    super.initState();
    _loadReport();
  }

  @override
  void dispose() {
    _photo?.dispose();
    super.dispose();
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
        _report = report;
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
    if (_report case final report?) await _loadPhoto(report);
  }

  Future<void> _loadPhoto(SavedReport report) async {
    if (_loadingPhoto) return;
    setState(() {
      _loadingPhoto = true;
      _photoFailed = false;
    });
    try {
      final bytes = await widget.repository.loadPhoto(widget.uid, report);
      if (!mounted) return;
      final photo = await _decodePhoto(bytes);
      if (!mounted) {
        photo.dispose();
        return;
      }
      setState(() => _photo = photo);
    } catch (_) {
      if (mounted) setState(() => _photoFailed = true);
    } finally {
      if (mounted) setState(() => _loadingPhoto = false);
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
                report.status == actionInProgressStatus)
              if (report.action case final action?) ...[
                const SizedBox(height: 8),
                ReportSharingSection(
                  state: widget.sharing!(),
                  action: action,
                  enrollments: widget.enrollments,
                ),
              ],
            const SizedBox(height: 16),
            if (_loadingPhoto)
              const LinearProgressIndicator(
                semanticsLabel: 'Memuat foto laporan',
              ),
            if (_photoFailed) ...[
              Semantics(
                liveRegion: true,
                child: const Text('Foto laporan tidak dapat dimuat.'),
              ),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: OutlinedButton(
                  onPressed: () => _loadPhoto(report),
                  child: const Text('Coba muat foto lagi'),
                ),
              ),
            ],
            if (_photo case final photo?)
              Semantics(
                image: true,
                label: 'Foto sampah',
                child: RawImage(image: photo, height: 220, fit: BoxFit.contain),
              ),
          ],
        ],
      ),
    );
  }
}
