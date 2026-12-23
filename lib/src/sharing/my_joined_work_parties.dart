import 'package:material_ui/material_ui.dart';

import 'work_party_card.dart';
import 'work_party_enrollment.dart';
import '../ui/components.dart';
import 'public_card.dart';

class MyJoinedWorkParties extends StatefulWidget {
  const MyJoinedWorkParties({
    super.key,
    required this.uid,
    required this.repository,
    this.refresh,
  });

  final String uid;
  final WorkPartyEnrollmentRepository? repository;

  /// Reloads from the first page, like pulling the list down.
  final Listenable? refresh;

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
    widget.refresh?.addListener(_load);
    _load();
  }

  @override
  void didUpdateWidget(MyJoinedWorkParties oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refresh != widget.refresh) {
      oldWidget.refresh?.removeListener(_load);
      widget.refresh?.addListener(_load);
    }
  }

  @override
  void dispose() {
    widget.refresh?.removeListener(_load);
    super.dispose();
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
        if (_loading)
          const LinearProgressIndicator(semanticsLabel: 'Memuat aksi diikuti'),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _load,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: pagePadding(
                context,
                const EdgeInsets.fromLTRB(20, 16, 20, 16),
              ),
              children: [
                if (_failed)
                  const NoticeBox(
                    'Aksi diikuti tidak dapat dimuat. Coba segarkan.',
                    icon: Icons.cloud_off_outlined,
                  ),
                if (repository == null)
                  const NoticeBox(
                    'Layanan pendaftaran belum tersedia.',
                    icon: Icons.settings_outlined,
                  )
                else if (_registrations.isEmpty && !_loading && !_failed)
                  const EmptyState(
                    icon: Icons.event_available_outlined,
                    title: 'Belum ikut aksi',
                    text:
                        'Gabung kerja bakti di Beranda untuk mulai '
                        'berkontribusi.',
                  ),
                for (final registration in _registrations)
                  PublicCardBuilder(
                    key: ValueKey(registration.listing.id),
                    listingId: registration.listing.id,
                    builder: (context, card) => WorkPartyCard(
                      listing: registration.listing,
                      card: card,
                      joined: true,
                      onTap: () => setState(() => _selected = registration),
                    ),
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
            child: const Text('Kembali ke daftar aksi'),
          ),
        ),
        WorkPartyHeading(listing, kind: 'Kerja bakti'),
        const NoticeBox('Sudah bergabung', tone: NoticeTone.success),
        if (_loading)
          const LinearProgressIndicator(semanticsLabel: 'Memuat titik temu')
        else if (_point case final point?)
          InfoCard(
            rows: [InfoRow(Icons.location_on_outlined, 'Titik temu', point)],
          )
        else ...[
          const NoticeBox(
            'Titik temu belum dapat dimuat.',
            tone: NoticeTone.warning,
          ),
          OutlinedButton(
            onPressed: _load,
            child: const Text('Coba muat titik temu lagi'),
          ),
        ],
      ],
    );
  }
}
