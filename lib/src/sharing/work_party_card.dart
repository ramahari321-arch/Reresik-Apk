import 'package:material_ui/material_ui.dart';

import '../ui/components.dart';
import '../ui/theme.dart';
import 'work_party_enrollment.dart';
import 'work_party_listing.dart';

/// Work party summary with its date, area and remaining room.
class WorkPartyCard extends StatelessWidget {
  const WorkPartyCard({
    super.key,
    required this.listing,
    required this.onTap,
    this.enrollment,
    this.joined = false,
    this.label,
    this.action,
  });

  final WorkPartyListing listing;
  final VoidCallback onTap;
  final WorkPartyEnrollment? enrollment;
  final bool joined;

  /// Line above the card content, such as the kind of invitation.
  final Widget? label;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final palette = ReresikPalette.of(context);
    final enrollment = this.enrollment;
    final past = !listing.scheduledAt.isAfter(DateTime.now());
    final state = past
        ? 'Sudah lewat'
        : joined
        ? 'Kamu ikut'
        : enrollment?.isFull ?? false
        ? 'Penuh'
        : 'Terbuka';
    return Card(
      child: Semantics(
        button: true,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (label case final label?) ...[
                  label,
                  const SizedBox(height: 12),
                ],
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    DateBadge(listing.timeZone.wallClock(listing.scheduledAt)),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            listing.area.label,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            listing.schedule,
                            style: TextStyle(color: palette.mutedText),
                          ),
                          const SizedBox(height: 6),
                          DotLabel(
                            enrollment == null
                                ? state
                                : '$state · ${enrollment.count}/${enrollment.quota} relawan',
                            color: past || state == 'Penuh'
                                ? palette.mutedText
                                : ReresikPalette.leaf,
                          ),
                          if (enrollment != null) ...[
                            const SizedBox(height: 10),
                            ThinProgress(enrollment.count / enrollment.quota),
                          ],
                        ],
                      ),
                    ),
                    if (joined)
                      Icon(
                        Icons.check_circle,
                        color: palette.primary,
                        size: 22,
                      ),
                  ],
                ),
                if (action case final action?) ...[
                  const SizedBox(height: 14),
                  action,
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Title block of a work party page.
class WorkPartyHeading extends StatelessWidget {
  const WorkPartyHeading(this.listing, {super.key, required this.kind});

  final WorkPartyListing listing;
  final String kind;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Pill(kind),
              const SizedBox(height: 10),
              Semantics(
                header: true,
                child: Text(
                  listing.area.label,
                  style: const TextStyle(
                    fontSize: 23,
                    height: 1.2,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -.5,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                listing.schedule,
                style: TextStyle(color: ReresikPalette.of(context).mutedText),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        DateBadge(listing.timeZone.wallClock(listing.scheduledAt)),
      ],
    ),
  );
}
