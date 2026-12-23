import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../fundraising/fundraising_listing.dart';
import '../fundraising/simulated_disbursement.dart';
import '../fundraising/simulated_disbursement_section.dart';
import '../sharing/report_sharing_section.dart';
import '../sharing/work_party_enrollment.dart';
import 'decode_report_photo.dart';
import 'report.dart';
import 'report_photo_client.dart';
import 'report_cleanup_section.dart';
import 'report_fundraising_section.dart';
import 'report_work_party_section.dart';
import '../onboarding/feature_guide.dart';
import '../ui/components.dart';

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
    this.fundraisingListings,
    this.disbursements,
  });

  final String uid;
  final String reportId;
  final ReportRepository repository;
  final ReportServices? evidenceServices;
  final CleanupEvidenceAttempt Function()? cleanupAttempt;
  final ReportSharingState Function()? sharing;
  final WorkPartyEnrollmentRepository? enrollments;
  final FundraisingListingRepository? fundraisingListings;
  final SimulatedDisbursementRepository? disbursements;

  @override
  State<ReportDetailScreen> createState() => _ReportDetailScreenState();
}

class _ReportDetailScreenState extends State<ReportDetailScreen> {
  SavedReport? _report;
  bool _loading = false;
  String? _error;
  int _reportRevision = 0;

  @override
  void initState() {
    super.initState();
    _loadReport();
  }

  Future<void> _loadReport() async {
    if (_loading) return;
    final revision = _reportRevision;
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
      if (revision != _reportRevision) {
        setState(() => _loading = false);
        return;
      }
      if (report?.action != null) {
        widget.cleanupAttempt?.call().observeReport(report!);
      }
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
  }

  void _acceptUpdate(SavedReport report) {
    setState(() {
      _reportRevision++;
      _report = report;
    });
  }

  @override
  Widget build(BuildContext context) {
    final report = _report;
    return SingleChildScrollView(
      padding: pagePadding(context),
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
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: GuideTarget(
                'detail-status',
                child: StatusChip(report.status),
              ),
            ),
            const SizedBox(height: 8),
            if (report.fundraisingListingId != null &&
                widget.disbursements != null)
              SimulatedDisbursementSection(
                key: ValueKey((report.id, widget.uid, widget.disbursements)),
                reportId: report.id,
                repository: widget.disbursements!,
              ),
            if ((report.action != null || report.fundraisingAction != null) &&
                _error == null)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: OutlinedButton(
                  onPressed: _loading ? null : _loadReport,
                  child: const Text('Segarkan detail laporan'),
                ),
              ),
            Text('Volume: ${report.volume}'),
            Text('Dikirim: ${formatReportDate(report.createdAt)}'),
            Text('Waktu foto: ${formatReportDate(report.capturedAt)}'),
            const SizedBox(height: 8),
            Text('Deskripsi: ${report.description}'),
            const SizedBox(height: 8),
            Text('Lintang: ${report.location.latitude.toStringAsFixed(6)}'),
            Text('Bujur: ${report.location.longitude.toStringAsFixed(6)}'),
            ...reportGpsAccuracy(report.location),
            const SizedBox(height: 16),
            GuideTarget(
              report.action == null && report.fundraisingAction == null
                  ? 'detail-tindak'
                  : null,
              // Keyed here so the section survives siblings coming and going.
              key: ValueKey((widget.uid, widget.reportId, widget.repository)),
              child: ReportWorkPartySection(
                report: report,
                uid: widget.uid,
                repository: widget.repository,
                onReport: _acceptUpdate,
              ),
            ),
            ReportFundraisingSection(
              key: ValueKey((
                'fundraising',
                widget.uid,
                widget.reportId,
                widget.repository,
              )),
              report: report,
              uid: widget.uid,
              repository: widget.repository,
              onReport: _acceptUpdate,
              publications: widget.fundraisingListings,
            ),
            if (widget.sharing != null)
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
                when (report.action != null ||
                        report.fundraisingAction != null &&
                            report.fundraisingListingId != null &&
                            report.fundraisingPublishedAt != null) &&
                    widget.cleanupAttempt != null)
              GuideTarget(
                report.status == 'Aksi Berjalan' ||
                        report.status == 'Bukti Ditolak'
                    ? 'detail-bukti'
                    : null,
                key: ValueKey((
                  report.status,
                  report.cleanupEvidence?.photoPath,
                )),
                child: ReportCleanupSection(
                  report: report,
                  uid: widget.uid,
                  services: services,
                  attempt: widget.cleanupAttempt!(),
                  onReport: _acceptUpdate,
                ),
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
  String? _photoError;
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
      _photoError = null;
    });
    try {
      final bytes = await widget.load();
      if (!mounted) return;
      final photo = await decodeReportPhoto(bytes);
      if (!mounted) {
        photo.dispose();
        return;
      }
      setState(() => _photo = photo);
    } catch (error) {
      if (mounted) {
        final name = widget.name;
        setState(() {
          _photoError = error is ReportPhotoUnavailable
              ? error.message
              : '${name[0].toUpperCase()}${name.substring(1)} tidak dapat dimuat.';
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return LinearProgressIndicator(semanticsLabel: 'Memuat ${widget.name}');
    }
    if (_photoError case final error?) {
      final name = widget.name;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(liveRegion: true, child: Text(error)),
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
