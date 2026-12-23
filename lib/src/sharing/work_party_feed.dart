import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'work_party_enrollment.dart';
import 'work_party_invitation.dart';
import 'work_party_listing.dart';
import '../onboarding/feature_guide.dart';
import '../ui/components.dart';

class WorkPartyFeed extends StatefulWidget {
  const WorkPartyFeed({
    super.key,
    required this.repository,
    required this.onOpen,
  });

  final WorkPartyListingRepository repository;
  final ValueChanged<String> onOpen;

  @override
  State<WorkPartyFeed> createState() => _WorkPartyFeedState();
}

class _WorkPartyFeedState extends State<WorkPartyFeed> {
  List<WorkPartyListing> _listings = [];
  Timer? _expiration;
  bool _loading = false;
  bool _failed = false;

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
      _loading = true;
      _failed = false;
      _listings = [];
    });
    try {
      final listings = await widget.repository.listUpcoming(DateTime.now());
      if (!mounted) return;
      setState(() => _listings = listings);
      _hidePast();
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _hidePast() {
    if (!mounted) return;
    final now = DateTime.now();
    setState(
      () => _listings = [
        for (final listing in _listings)
          if (listing.scheduledAt.isAfter(now)) listing,
      ],
    );
    if (_listings.isNotEmpty) {
      // Repository sorts by ascending schedule.
      _expiration = Timer(
        _listings.first.scheduledAt.difference(now),
        _hidePast,
      );
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        'Kerja bakti terbuka',
        style: Theme.of(context).textTheme.titleLarge,
      ),
      const SizedBox(height: 8),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: OutlinedButton(
          onPressed: _loading ? null : _refresh,
          child: const Text('Segarkan aksi'),
        ),
      ),
      if (_loading)
        const LinearProgressIndicator(semanticsLabel: 'Memuat aksi terbuka')
      else if (_failed)
        const Text('Daftar aksi terbuka tidak dapat dimuat.')
      else if (_listings.isEmpty)
        const Text('Belum ada kerja bakti terbuka yang akan datang.'),
      for (final (index, listing) in _listings.indexed)
        GuideTarget(
          index == 0 ? 'event-card' : null,
          child: CardTile(
            icon: Icons.groups_outlined,
            title: listing.area.label,
            subtitle: listing.schedule,
            onTap: () => widget.onOpen(listing.id),
          ),
        ),
    ],
  );
}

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
          Text(
            listing.area.label,
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          Text(listing.schedule),
          if (!_loading && enrollment != null)
            Text('Relawan: ${enrollment.count} / ${enrollment.quota}'),
          if (_registration != null) ...[
            const Text('Sudah bergabung'),
            if (_meetingPoint case final point?) Text('Titik temu: $point'),
          ] else if (!_loading) ...[
            if (_registrationCheckFailed || _enrollmentCheckFailed)
              const Text('Pendaftaran belum dapat diperiksa di server.')
            else if (enrollment != null)
              if (enrollment.isFull)
                const Text('Kuota relawan penuh.')
              else
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: FilledButton(
                    onPressed: _join,
                    child: Text(
                      _joinUnconfirmed ? 'Coba gabung lagi' : 'Gabung',
                    ),
                  ),
                )
            else if (widget.enrollments != null && _message == null)
              const Text('Pendaftaran belum dibuka.'),
          ],
        ] else if (!_loading)
          Semantics(
            liveRegion: true,
            child: Text(
              _failed || _registrationCheckFailed
                  ? '$label tidak dapat dimuat.'
                  : '$label tidak tersedia.',
            ),
          ),
        if (_message case final message?)
          Semantics(liveRegion: true, child: Text(message)),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: OutlinedButton(
            onPressed: _loading ? null : _refresh,
            child: Text(
              _joinUnconfirmed
                  ? 'Periksa pendaftaran di server'
                  : 'Segarkan aksi',
            ),
          ),
        ),
      ],
    );
  }
}
