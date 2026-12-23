import 'package:material_ui/material_ui.dart';

import 'work_party_enrollment.dart';
import 'work_party_listing.dart';
import '../ui/components.dart';

class ReportEnrollmentSection extends StatefulWidget {
  const ReportEnrollmentSection({
    super.key,
    required this.repository,
    required this.uid,
    required this.reportId,
    required this.listing,
    this.privateRepository,
    this.canActivate = true,
  });

  final WorkPartyEnrollmentRepository repository;
  final String uid;
  final String reportId;
  final WorkPartyListing listing;
  final WorkPartyPrivateEnrollmentRepository? privateRepository;
  final bool canActivate;

  @override
  State<ReportEnrollmentSection> createState() =>
      _ReportEnrollmentSectionState();
}

class _ReportEnrollmentSectionState extends State<ReportEnrollmentSection> {
  WorkPartyEnrollment? _enrollment;
  bool _busy = false;
  bool _checked = false;
  bool _confirming = false;
  String? _message;

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() => _run(
    () =>
        widget.privateRepository?.getPrivateEnrollment(widget.listing.id) ??
        widget.repository.getEnrollment(widget.listing.id),
    'Status pendaftaran belum dapat dikonfirmasi.',
  );

  Future<void> _activate() async {
    if (!widget.canActivate ||
        !_confirming ||
        !_checked ||
        _enrollment != null) {
      return;
    }
    if (!widget.listing.scheduledAt.isAfter(DateTime.now())) {
      await _check();
      return;
    }
    await _run(
      () => widget.repository.activate(
        widget.uid,
        widget.reportId,
        widget.listing.id,
      ),
      'Pembukaan pendaftaran belum dikonfirmasi. Periksa di server.',
    );
  }

  Future<void> _run(
    Future<WorkPartyEnrollment?> Function() operation,
    String failure,
  ) async {
    if (!mounted || _busy) return;
    setState(() {
      _busy = true;
      _checked = false;
      _confirming = false;
      _message = null;
    });
    try {
      final enrollment = await operation();
      if (!mounted) return;
      setState(() {
        _enrollment = enrollment;
        _checked = true;
      });
    } on WorkPartyEnrollmentFailure catch (error) {
      if (!mounted) return;
      setState(() {
        _message = switch (error) {
          WorkPartyEnrollmentFailure.unavailable =>
            widget.privateRepository == null
                ? 'Aksi terbuka sudah tidak tersedia.'
                : 'Pendaftaran khusus undangan sudah tidak tersedia.',
          WorkPartyEnrollmentFailure.rejected => 'Server menolak pembukaan pendaftaran. Periksa jadwal atau cek kembali di server.',
          _ => failure,
        };
      });
    } catch (_) {
      if (mounted) setState(() => _message = failure);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 10,
    children: [
      if (_busy)
        const LinearProgressIndicator(
          semanticsLabel: 'Mengonfirmasi status pendaftaran',
        )
      else if (!_checked) ...[
        if (_message case final message?)
          NoticeBox(message, margin: EdgeInsets.zero),
        OutlinedButton(
          onPressed: _check,
          child: const Text('Periksa pendaftaran di server'),
        ),
      ] else if (_enrollment case final enrollment?) ...[
        Text(
          'Pendaftaran dibuka · Relawan: ${enrollment.count} / ${enrollment.quota}',
        ),
        if (widget.privateRepository != null)
          TextButton(onPressed: _check, child: const Text('Segarkan kuota')),
      ] else if (widget.privateRepository != null)
        const Text('Pendaftaran khusus undangan tidak tersedia.')
      else if (!widget.canActivate)
        const Text('Pendaftaran sudah ditutup.')
      else if (_confirming) ...[
        const Text(
          'Akun yang masuk dapat melihat kuota dan jumlah relawan pada aksi terbuka. '
          'Hanya peserta terdaftar dapat melihat titik temu. Inisiator tidak memakai kursi relawan. '
          'Menarik aksi menutup pendaftaran baru tanpa membatalkan jadwal peserta terdaftar.',
        ),
        FilledButton(
          onPressed: _activate,
          child: const Text('Konfirmasi buka pendaftaran'),
        ),
        TextButton(
          onPressed: () => setState(() => _confirming = false),
          child: const Text('Batal'),
        ),
      ] else if (widget.listing.scheduledAt.isAfter(DateTime.now()))
        OutlinedButton(
          onPressed: () => setState(() => _confirming = true),
          child: const Text('Buka pendaftaran'),
        )
      else ...[
        const Text('Menurut jam perangkat, jadwal kerja bakti sudah lewat.'),
        OutlinedButton(
          onPressed: _check,
          child: const Text('Periksa pendaftaran di server'),
        ),
      ],
    ],
  );
}
