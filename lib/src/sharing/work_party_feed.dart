import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'work_party_enrollment.dart';
import 'work_party_invitation.dart';
import 'work_party_listing.dart';
import '../ui/components.dart';
import '../ui/theme.dart';
import 'work_party_card.dart';

class WorkPartyListingDetail extends StatefulWidget {
  const WorkPartyListingDetail({
    super.key,
    required this.repository,
    required this.id,
    this.enrollments,
    this.uid,
  }) : invitations = null,
       privateEnrollments = null;

  const WorkPartyListingDetail.invitation({
    super.key,
    required this.invitations,
    required this.privateEnrollments,
    required this.enrollments,
    required this.uid,
    required this.id,
  }) : repository = null;

  final WorkPartyListingRepository? repository;
  final String id;
  final WorkPartyEnrollmentRepository? enrollments;
  final String? uid;
  final WorkPartyInvitationRepository? invitations;
  final WorkPartyPrivateEnrollmentRepository? privateEnrollments;

  @override
  State<WorkPartyListingDetail> createState() => _WorkPartyListingDetailState();
}

class _WorkPartyListingDetailState extends State<WorkPartyListingDetail> {
  WorkPartyListing? _listing;
  WorkPartyRegistration? _registration;
  WorkPartyEnrollment? _enrollment;
  String? _meetingPoint;
  String? _message;
  Timer? _expiration;
  bool _loading = false;
  bool _failed = false;
  bool _registrationCheckFailed = false;
  bool _enrollmentCheckFailed = false;
  bool _joinUnconfirmed = false;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void dispose() {
    _expiration?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    if (!mounted || _loading) return;
    _expiration?.cancel();
    setState(() {
      _listing = null;
      _registration = null;
      _enrollment = null;
      _meetingPoint = null;
      _message = null;
      _loading = true;
      _failed = false;
      _registrationCheckFailed = false;
      _enrollmentCheckFailed = false;
    });
    try {
      final enrollments = widget.enrollments;
      final uid = widget.uid;
      await _loadListing();
      if (!mounted || enrollments == null || uid == null) return;
      try {
        final registration = await enrollments.getRegistration(uid, widget.id);
        if (!mounted) return;
        if (registration != null) {
          // A private receipt cannot resolve a public URL after withdrawal.
          final repository = widget.repository;
          if (_listing == null &&
              repository is WorkPartyInvitationRepository &&
              await (repository as WorkPartyInvitationRepository)
                  .hasOwnInvitation(uid, widget.id)) {
            return;
          }
          if (mounted) await _showMember(enrollments, registration);
        }
      } catch (_) {
        if (mounted) setState(() => _registrationCheckFailed = true);
      }
      if (mounted && _listing != null) await _loadEnrollment(enrollments);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadListing() async {
    try {
      final listing =
          await (widget.invitations?.getPrivate(widget.id) ??
              widget.repository?.get(widget.id) ??
              (throw StateError('Layanan aksi tidak tersedia.')));
      if (!mounted || listing == null) return;
      final remaining = listing.scheduledAt.difference(DateTime.now());
      if (remaining <= Duration.zero) return;
      setState(() => _listing = listing);
      _expiration = Timer(remaining, () {
        if (mounted) {
          setState(() {
            _listing = null;
            _enrollment = null;
          });
        }
      });
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _loadEnrollment(WorkPartyEnrollmentRepository repository) async {
    try {
      final enrollment = widget.invitations == null
          ? await repository.getEnrollment(widget.id)
          : await widget.privateEnrollments?.getPrivateEnrollment(widget.id);
      if (mounted && _listing != null) setState(() => _enrollment = enrollment);
    } on WorkPartyEnrollmentFailure catch (error) {
      if (!mounted) return;
      setState(() {
        if (error == WorkPartyEnrollmentFailure.unavailable) {
          _listing = null;
        } else {
          _enrollmentCheckFailed = true;
        }
        _enrollment = null;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _enrollmentCheckFailed = true;
          _enrollment = null;
        });
      }
    }
  }

  Future<void> _showMember(
    WorkPartyEnrollmentRepository repository,
    WorkPartyRegistration registration,
  ) async {
    setState(() {
      _registration = registration;
      _joinUnconfirmed = false;
    });
    try {
      final point = await repository.getMeetingPoint(registration.listing.id);
      if (mounted) setState(() => _meetingPoint = point);
    } catch (_) {
      if (mounted) setState(() => _message = 'Titik temu belum dapat dimuat.');
    }
  }

  Future<void> _join() async {
    final repository = widget.enrollments;
    final uid = widget.uid;
    final listing = _listing;
    if (_loading ||
        _registration != null ||
        _registrationCheckFailed ||
        _enrollment?.isFull != false ||
        repository == null ||
        (widget.invitations != null && widget.privateEnrollments == null) ||
        uid == null ||
        listing == null) {
      return;
    }
    if (!listing.scheduledAt.isAfter(DateTime.now())) {
      await _refresh();
      return;
    }
    setState(() {
      _loading = true;
      _message = null;
    });
    try {
      final registration = widget.invitations == null
          ? await repository.join(uid, widget.id)
          : await widget.privateEnrollments!.joinPrivate(uid, widget.id);
      if (!mounted) return;
      await _showMember(repository, registration);
      if (mounted && _listing != null) await _loadEnrollment(repository);
    } on WorkPartyEnrollmentFailure catch (error) {
      if (!mounted) return;
      setState(() {
        switch (error) {
          case WorkPartyEnrollmentFailure.full:
            if (_enrollment case final enrollment? when _listing != null) {
              _enrollment = WorkPartyEnrollment(
                enrollment.quota,
                enrollment.quota,
              );
            }
            _joinUnconfirmed = false;
          case WorkPartyEnrollmentFailure.unavailable:
            _enrollment = null;
            _listing = null;
            _joinUnconfirmed = false;
            _message = 'Pendaftaran sudah tidak tersedia.';
          case WorkPartyEnrollmentFailure.rejected:
            _message = 'Server menolak pendaftaran. Periksa jadwal aksi. Inisiator tidak memakai kursi relawan.';
          case WorkPartyEnrollmentFailure.unconfirmed:
            _markJoinUnconfirmed();
        }
      });
    } catch (_) {
      if (mounted) setState(_markJoinUnconfirmed);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _markJoinUnconfirmed() {
    _joinUnconfirmed = true;
    _message = 'Hasil pendaftaran belum dikonfirmasi. Periksa di server atau coba gabung lagi.';
  }

  @override
  Widget build(BuildContext context) {
    final listing = _registration?.listing ?? _listing;
    final enrollment = _enrollment;
    final label = widget.invitations == null
        ? 'Aksi terbuka'
        : 'Aksi khusus undangan';
    final registered = _registration != null;
    return ListView(
      padding: pagePadding(context),
      children: [
        if (_loading)
          LinearProgressIndicator(
            semanticsLabel: listing == null
                ? 'Memuat $label'
                : 'Memuat detail pendaftaran',
          ),
        if (listing != null) ...[
          WorkPartyHeading(
            listing,
            kind: widget.invitations == null
                ? 'Kerja bakti'
                : 'Khusus undangan',
          ),
          InfoCard(
            rows: [
              if (_meetingPoint case final point? when registered)
                InfoRow(Icons.location_on_outlined, 'Titik temu', point)
              else if (!registered)
                const InfoRow(
                  Icons.lock_outline,
                  'Lokasi berkumpul',
                  'Dibagikan setelah kamu bergabung',
                ),
              if (!_loading && enrollment != null)
                InfoRow(
                  Icons.groups_outlined,
                  'Relawan',
                  '${enrollment.count} / ${enrollment.quota}',
                ),
            ],
            footer: !_loading && enrollment != null
                ? ThinProgress(enrollment.count / enrollment.quota)
                : null,
          ),
          if (registered)
            const NoticeBox('Sudah bergabung', tone: NoticeTone.success)
          else if (!_loading) ...[
            if (_registrationCheckFailed || _enrollmentCheckFailed)
              const NoticeBox(
                'Pendaftaran belum dapat diperiksa di server.',
                tone: NoticeTone.warning,
              )
            else if (enrollment != null)
              if (enrollment.isFull)
                const NoticeBox('Kuota relawan penuh.')
              else ...[
                FilledButton(
                  style: largeButtonStyle,
                  onPressed: _join,
                  child: Text(_joinUnconfirmed ? 'Coba gabung lagi' : 'Gabung'),
                ),
                const SizedBox(height: 12),
              ]
            else if (widget.enrollments != null && _message == null)
              const NoticeBox('Pendaftaran belum dibuka.'),
          ],
        ] else if (!_loading)
          NoticeBox(
            _failed || _registrationCheckFailed
                ? '$label tidak dapat dimuat.'
                : '$label tidak tersedia.',
          ),
        if (_message case final message?)
          NoticeBox(message, tone: NoticeTone.warning),
        OutlinedButton(
          onPressed: _loading ? null : _refresh,
          child: Text(
            _joinUnconfirmed
                ? 'Periksa pendaftaran di server'
                : 'Segarkan aksi',
          ),
        ),
      ],
    );
  }
}
