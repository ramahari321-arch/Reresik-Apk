import 'package:material_ui/material_ui.dart';

import 'work_party_enrollment.dart';
import '../ui/components.dart';

class MyJoinedWorkParties extends StatefulWidget {
  const MyJoinedWorkParties({
    super.key,
    required this.uid,
    required this.repository,
    required this.onOpenReports,
  });

  final String uid;
  final WorkPartyEnrollmentRepository? repository;
  final VoidCallback onOpenReports;

  @override
  State<MyJoinedWorkParties> createState() => _MyJoinedWorkPartiesState();
}

class _MyJoinedWorkPartiesState extends State<MyJoinedWorkParties> {
  List<WorkPartyRegistration> _registrations = [];
  WorkPartyRegistrationCursor? _next;
  WorkPartyRegistration? _selected;
  bool _loading = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({WorkPartyRegistrationCursor? after}) async {
    final repository = widget.repository;
    if (_loading || repository == null) return;
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final page = await repository.listOwnRegistrations(
        widget.uid,
        after: after,
      );
      if (!mounted) return;
      setState(() {
        _registrations = after == null
            ? page.registrations
            : [..._registrations, ...page.registrations];
        _next = page.next;
      });
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final selected = _selected;
    final repository = widget.repository;
    if (selected != null && repository != null) {
      return _JoinedWorkPartyDetail(
        key: ValueKey(selected.listing.id),
        registration: selected,
        repository: repository,
        onBack: () => setState(() => _selected = null),
      );
    }
    final next = _next;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 8),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            children: [
              Text(
                'Aksi Diikuti',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              OutlinedButton(
                onPressed: widget.onOpenReports,
                child: const Text('Laporan Saya'),
              ),
              if (repository != null)
                TextButton(
                  onPressed: _loading ? null : _load,
                  child: const Text('Segarkan'),
                ),
            ],
          ),
        ),
        if (_loading)
          const LinearProgressIndicator(semanticsLabel: 'Memuat aksi diikuti'),
        if (_failed)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
            child: Semantics(
              liveRegion: true,
              child: const Text('Aksi diikuti tidak dapat dimuat. Coba lagi.'),
            ),
          ),
        Expanded(
          child: ListView(
            padding: pagePadding(
              context,
              const EdgeInsets.fromLTRB(24, 4, 24, 16),
            ),
            children: [
              if (repository == null)
                const Text('Layanan pendaftaran belum tersedia.')
              else if (_registrations.isEmpty && !_loading && !_failed)
                const Text('Belum ada aksi yang diikuti.'),
              for (final registration in _registrations)
                CardTile(
                  icon: Icons.groups_outlined,
                  title: registration.listing.area.label,
                  subtitle: registration.listing.schedule,
                  onTap: () => setState(() => _selected = registration),
                ),
              if (next != null)
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: OutlinedButton(
                    onPressed: _loading ? null : () => _load(after: next),
                    child: const Text('Muat lebih banyak'),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _JoinedWorkPartyDetail extends StatefulWidget {
  const _JoinedWorkPartyDetail({
    super.key,
    required this.registration,
    required this.repository,
    required this.onBack,
  });

  final WorkPartyRegistration registration;
  final WorkPartyEnrollmentRepository repository;
  final VoidCallback onBack;

  @override
  State<_JoinedWorkPartyDetail> createState() => _JoinedWorkPartyDetailState();
}

class _JoinedWorkPartyDetailState extends State<_JoinedWorkPartyDetail> {
  String? _point;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (_loading) return;
    setState(() => _loading = true);
    try {
      final point = await widget.repository.getMeetingPoint(
        widget.registration.listing.id,
      );
      if (mounted) setState(() => _point = point);
    } catch (_) {
      if (mounted) setState(() => _point = null);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final listing = widget.registration.listing;
    return ListView(
      padding: pagePadding(context),
      children: [
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton(
            onPressed: widget.onBack,
            child: const Text('Kembali ke Aksi Diikuti'),
          ),
        ),
        Text(listing.area.label, style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        Text(listing.schedule),
        const Text('Sudah bergabung'),
        if (_loading)
          const LinearProgressIndicator(semanticsLabel: 'Memuat titik temu')
        else if (_point case final point?)
          Text('Titik temu: $point')
        else ...[
          Semantics(
            liveRegion: true,
            child: const Text('Titik temu belum dapat dimuat.'),
          ),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: OutlinedButton(
              onPressed: _load,
              child: const Text('Coba muat titik temu lagi'),
            ),
          ),
        ],
      ],
    );
  }
}
