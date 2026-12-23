import 'dart:ui' as ui;

import 'package:flutter/services.dart';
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
import '../ui/theme.dart';
import 'report_mini_map.dart';
import '../ui/photo_viewer.dart';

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
      padding: pagePadding(context, const EdgeInsets.only(bottom: 20)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (report != null)
            // Keyed so a refresh does not download the photos again.
            _Photos(
              key: ValueKey((report.id, report.photoPath)),
              children: [
                _PrivateReportPhoto(
                  key: ValueKey((report.id, report.photoPath)),
                  load: () => widget.repository.loadPhoto(widget.uid, report),
                  name: 'foto laporan',
                  label: 'Foto sampah',
                  caption: switch ((
                    report.cleanupEvidence,
                    report.photoFromGallery,
                  )) {
                    (null, false) => null,
                    (null, true) => 'Dari galeri',
                    (_, false) => 'Sebelum',
                    (_, true) => 'Sebelum · galeri',
                  },
                ),
                if (report.cleanupEvidence case final evidence?)
                  _PrivateReportPhoto(
                    key: ValueKey(evidence.photoPath),
                    load: () =>
                        widget.repository.loadCleanupPhoto(widget.uid, report),
                    name: 'foto sesudah',
                    label: 'Foto sesudah pembersihan',
                    caption: 'Sesudah',
                  ),
              ],
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_loading)
                  const LinearProgressIndicator(
                    semanticsLabel: 'Memuat detail laporan',
                  ),
                if (_error case final error?) ...[
                  NoticeBox(error, tone: NoticeTone.danger),
                  OutlinedButton(
                    onPressed: _loadReport,
                    child: const Text('Coba muat laporan lagi'),
                  ),
                  const SizedBox(height: 12),
                ],
                if (report != null) ...[
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: StatusChip(report.status),
                  ),
                  const SizedBox(height: 10),
                  Semantics(
                    header: true,
                    child: Text(
                      '${report.category} · ${report.volume}',
                      style: const TextStyle(
                        fontSize: 23,
                        height: 1.2,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -.5,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  GuideTarget(
                    'detail-status',
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 16,
                        ),
                        child: _Timeline(report.status),
                      ),
                    ),
                  ),
                  InfoCard(
                    rows: [
                      InfoRow(Icons.notes, 'Deskripsi', report.description),
                      InfoRow(
                        Icons.schedule,
                        'Dikirim',
                        formatReportDate(report.createdAt),
                      ),
                      InfoRow(
                        Icons.photo_camera_outlined,
                        // Not every gallery photo says when it was taken.
                        report.photoFromGallery
                            ? 'Waktu foto (perkiraan)'
                            : 'Waktu foto',
                        formatReportDate(report.capturedAt),
                      ),
                    ],
                  ),
                  _LocationCard(report.location),
                  if (report.action == null &&
                      report.fundraisingAction == null &&
                      report.status == reportedStatus)
                    const SectionLabel('Tindak lanjuti laporan'),
                  GuideTarget(
                    report.action == null && report.fundraisingAction == null
                        ? 'detail-tindak'
                        : null,
                    // Keyed here so the section survives siblings coming and going.
                    key: ValueKey((
                      widget.uid,
                      widget.reportId,
                      widget.repository,
                    )),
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
                  if (report.fundraisingListingId != null &&
                      widget.disbursements != null)
                    SimulatedDisbursementSection(
                      key: ValueKey((
                        report.id,
                        widget.uid,
                        widget.disbursements,
                      )),
                      reportId: report.id,
                      repository: widget.disbursements!,
                    ),
                  if (widget.sharing != null)
                    if (report.action case final action?) ...[
                      ReportSharingSection(
                        state: widget.sharing!(),
                        action: action,
                        enrollments: widget.enrollments,
                        loadPhoto: () =>
                            widget.repository.loadPhoto(widget.uid, report),
                        canManageSignups:
                            report.status == actionInProgressStatus,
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
                  if ((report.action != null ||
                          report.fundraisingAction != null) &&
                      _error == null)
                    OutlinedButton(
                      onPressed: _loading ? null : _loadReport,
                      child: const Text('Segarkan detail laporan'),
                    ),
                  _ReportId(report.id),
                ],
              ],
            ),
          ),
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
    this.caption,
  });

  final Future<Uint8List> Function() load;
  final String name;
  final String label;

  /// Shown over the photo when two are compared.
  final String? caption;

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
    final palette = ReresikPalette.of(context);
    if (_loading) {
      return Center(
        child: CircularProgressIndicator(
          semanticsLabel: 'Memuat ${widget.name}',
        ),
      );
    }
    if (_photoError case final error?) {
      final name = widget.name;
      return Center(
        child: SingleChildScrollView(
          primary: false,
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.image_not_supported_outlined,
                color: palette.mutedText,
              ),
              const SizedBox(height: 8),
              Semantics(
                liveRegion: true,
                child: Text(error, textAlign: TextAlign.center),
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: _load,
                child: Text(
                  name == 'foto laporan'
                      ? 'Coba muat foto lagi'
                      : 'Coba muat $name lagi',
                  textAlign: TextAlign.center,
                ),
              ),
            ],
          ),
        ),
      );
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        if (_photo case final photo?)
          ZoomablePhoto(image: photo, label: widget.label),
        if (widget.caption case final caption?)
          Positioned(
            top: 10,
            left: 10,
            child: ExcludeSemantics(child: PhotoCaption(caption)),
          ),
      ],
    );
  }
}

/// One photo across the page, or before and after side by side.
class _Photos extends StatelessWidget {
  const _Photos({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => Container(
      height: (constraints.maxWidth * .72).clamp(200.0, 320.0),
      color: ReresikPalette.of(context).field,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 3,
        children: [for (final child in children) Expanded(child: child)],
      ),
    ),
  );
}

/// The four stages every report passes.
class _Timeline extends StatelessWidget {
  const _Timeline(this.status);

  final String status;

  static const _steps = ['Laporan', 'Aksi', 'Verifikasi', 'Selesai'];

  @override
  Widget build(BuildContext context) {
    final palette = ReresikPalette.of(context);
    final finished = status == cleanupCompletedStatus;
    final rejected = status == cleanupRejectedStatus;
    final current = switch (status) {
      actionInProgressStatus => 1,
      awaitingVerificationStatus || cleanupRejectedStatus => 2,
      cleanupCompletedStatus => 3,
      _ => 0,
    };
    Widget line(bool visible, bool reached) => Expanded(
      child: Container(
        height: 2,
        color: !visible
            ? Colors.transparent
            : reached
            ? ReresikPalette.leaf
            : palette.outline,
      ),
    );
    return Semantics(
      label: 'Tahap ${current + 1} dari ${_steps.length}: $status',
      excludeSemantics: true,
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.3,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final (index, step) in _steps.indexed)
              Expanded(
                child: Column(
                  children: [
                    Row(
                      children: [
                        line(index > 0, index <= current),
                        _dot(palette, index, current, finished, rejected),
                        line(index < _steps.length - 1, index < current),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      index == current && rejected ? 'Ditolak' : step,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: index <= current
                            ? palette.text
                            : palette.mutedText,
                        fontWeight: index <= current
                            ? FontWeight.w600
                            : FontWeight.w400,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _dot(
    ReresikPalette palette,
    int index,
    int current,
    bool finished,
    bool rejected,
  ) {
    final done = index < current || finished;
    final failed = index == current && rejected;
    final color = failed
        ? palette.onSoftRed
        : index <= current
        ? palette.primary
        : palette.outline;
    return Container(
      width: 26,
      height: 26,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: done
            ? palette.primary
            : failed
            ? palette.softRed
            : palette.card,
        border: Border.all(color: color, width: 2),
      ),
      child: done || failed
          ? Icon(
              failed ? Icons.close : Icons.check,
              size: 14,
              color: failed ? palette.onSoftRed : palette.onPrimary,
            )
          : Text(
              '${index + 1}',
              textScaler: TextScaler.noScaling,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: index == current ? palette.primary : palette.mutedText,
              ),
            ),
    );
  }
}

Future<void> _copy(BuildContext context, String text, String name) async {
  var message = '$name disalin.';
  try {
    await Clipboard.setData(ClipboardData(text: text));
  } catch (_) {
    message = '$name tidak dapat disalin.';
  }
  if (context.mounted) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }
}

class _LocationCard extends StatelessWidget {
  const _LocationCard(this.location);

  final ReportLocation location;

  @override
  Widget build(BuildContext context) {
    final latitude = location.latitude.toStringAsFixed(6);
    final longitude = location.longitude.toStringAsFixed(6);
    return Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ReportMiniMap(location),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
            child: Row(
              children: [
                Expanded(
                  child: DefaultTextStyle.merge(
                    style: TextStyle(
                      color: ReresikPalette.of(context).mutedText,
                      fontSize: 13,
                      height: 1.4,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Lintang: $latitude'),
                        Text('Bujur: $longitude'),
                        ...reportGpsAccuracy(location),
                      ],
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Salin koordinat',
                  onPressed: () =>
                      _copy(context, '$latitude, $longitude', 'Koordinat'),
                  icon: const Icon(Icons.copy_outlined, size: 20),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The admin needs this ID to record a disbursement.
class _ReportId extends StatelessWidget {
  const _ReportId(this.id);

  final String id;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 4),
    child: Center(
      child: TextButton.icon(
        style: TextButton.styleFrom(
          foregroundColor: ReresikPalette.of(context).mutedText,
        ),
        onPressed: () => _copy(context, id, 'ID laporan'),
        icon: const Icon(Icons.copy_outlined, size: 16),
        label: const Text('Salin ID laporan', style: TextStyle(fontSize: 13)),
      ),
    ),
  );
}
