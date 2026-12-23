import 'package:material_ui/material_ui.dart';

import 'work_party_enrollment.dart';
import 'work_party_feed.dart';
import 'work_party_invitation.dart';
import '../ui/components.dart';

class MyWorkPartyInvitations extends StatefulWidget {
  const MyWorkPartyInvitations({
    super.key,
    required this.uid,
    required this.repository,
    required this.enrollments,
    required this.privateEnrollments,
    required this.onOpenReports,
  });

  final String uid;
  final WorkPartyInvitationRepository repository;
  final WorkPartyEnrollmentRepository? enrollments;
  final WorkPartyPrivateEnrollmentRepository? privateEnrollments;
  final VoidCallback onOpenReports;

  @override
  State<MyWorkPartyInvitations> createState() => _MyWorkPartyInvitationsState();
}

class _MyWorkPartyInvitationsState extends State<MyWorkPartyInvitations> {
  List<WorkPartyInvitation> _invitations = [];
  WorkPartyInvitationCursor? _next;
  String? _selected;
  bool _loading = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({WorkPartyInvitationCursor? after}) async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final page = await widget.repository.listOwnInvitations(
        widget.uid,
        after: after,
      );
      if (!mounted) return;
      setState(() {
        _invitations = after == null
            ? page.invitations
            : [..._invitations, ...page.invitations];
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
              Text('Undangan', style: Theme.of(context).textTheme.titleLarge),
              if (selected != null)
                OutlinedButton(
                  onPressed: () => setState(() => _selected = null),
                  child: const Text('Kembali ke Undangan'),
                )
              else ...[
                OutlinedButton(
                  onPressed: widget.onOpenReports,
                  child: const Text('Laporan Saya'),
                ),
                TextButton(
                  onPressed: _loading ? null : _load,
                  child: const Text('Segarkan'),
                ),
              ],
            ],
          ),
        ),
        if (selected != null)
          Expanded(
            child: WorkPartyListingDetail.invitation(
              key: ValueKey((widget.uid, selected)),
              invitations: widget.repository,
              enrollments: widget.enrollments,
              privateEnrollments: widget.privateEnrollments,
              uid: widget.uid,
              id: selected,
            ),
          )
        else ...[
          if (_loading)
            const LinearProgressIndicator(semanticsLabel: 'Memuat undangan'),
          Expanded(
            child: ListView(
              padding: pagePadding(
                context,
                const EdgeInsets.fromLTRB(24, 4, 24, 16),
              ),
              children: [
                if (_failed)
                  Semantics(
                    liveRegion: true,
                    child: const Text(
                      'Undangan tidak dapat dimuat. Coba lagi.',
                    ),
                  )
                else if (_invitations.isEmpty && !_loading)
                  const Text('Belum ada undangan.'),
                for (final invitation in _invitations)
                  CardTile(
                    icon: Icons.mail_outline,
                    title: invitation.listing.area.label,
                    subtitle: invitation.listing.schedule,
                    onTap: () =>
                        setState(() => _selected = invitation.listing.id),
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
      ],
    );
  }
}
