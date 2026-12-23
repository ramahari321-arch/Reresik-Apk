import 'package:material_ui/material_ui.dart';

import 'work_party_enrollment.dart';
import 'work_party_card.dart';
import 'work_party_feed.dart';
import 'work_party_invitation.dart';
import '../ui/components.dart';
import '../ui/format.dart';
import '../ui/theme.dart';
import 'public_card.dart';

class MyWorkPartyInvitations extends StatefulWidget {
  const MyWorkPartyInvitations({
    super.key,
    required this.uid,
    required this.repository,
    required this.enrollments,
    required this.privateEnrollments,
    this.refresh,
  });

  final String uid;
  final WorkPartyInvitationRepository repository;
  final WorkPartyEnrollmentRepository? enrollments;
  final WorkPartyPrivateEnrollmentRepository? privateEnrollments;

  /// Reloads from the first page, like pulling the list down.
  final Listenable? refresh;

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
    widget.refresh?.addListener(_load);
    _load();
  }

  @override
  void didUpdateWidget(MyWorkPartyInvitations oldWidget) {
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
        if (selected != null) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: OutlinedButton(
                onPressed: () => setState(() => _selected = null),
                child: const Text('Kembali ke Undangan'),
              ),
            ),
          ),
          Expanded(
            child: WorkPartyListingDetail.invitation(
              key: ValueKey((widget.uid, selected)),
              invitations: widget.repository,
              enrollments: widget.enrollments,
              privateEnrollments: widget.privateEnrollments,
              uid: widget.uid,
              id: selected,
            ),
          ),
        ] else ...[
          if (_loading)
            const LinearProgressIndicator(semanticsLabel: 'Memuat undangan'),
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
                      'Undangan tidak dapat dimuat. Coba segarkan.',
                      icon: Icons.cloud_off_outlined,
                    )
                  else if (_invitations.isEmpty && !_loading)
                    const EmptyState(
                      icon: Icons.mail_outline,
                      title: 'Belum ada undangan',
                      text:
                          'Bagikan kode akunmu dari Profil supaya bisa '
                          'diundang.',
                    ),
                  for (final invitation in _invitations)
                    _InvitationCard(
                      invitation: invitation,
                      onOpen: () =>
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
          ),
        ],
      ],
    );
  }
}

class _InvitationCard extends StatelessWidget {
  const _InvitationCard({required this.invitation, required this.onOpen});

  final WorkPartyInvitation invitation;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final palette = ReresikPalette.of(context);
    return PublicCardBuilder(
      listingId: invitation.listing.id,
      builder: (context, card) => WorkPartyCard(
        listing: invitation.listing,
        card: card,
        onTap: onOpen,
        label: Row(
          children: [
            Icon(Icons.mail_outline, size: 16, color: palette.onSoftGreen),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Kamu diundang · ${formatRelative(invitation.invitedAt)}',
                style: TextStyle(
                  color: palette.onSoftGreen,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
        action: OutlinedButton(
          onPressed: onOpen,
          child: const Text('Lihat detail'),
        ),
      ),
    );
  }
}
