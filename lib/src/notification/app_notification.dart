import 'package:material_ui/material_ui.dart';

import '../report/report.dart';
import '../sharing/work_party_enrollment.dart';
import '../sharing/work_party_invitation.dart';

/// Where tapping a notification leads.
@immutable
class NotificationTarget {
  const NotificationTarget.report(String this.reportId) : _page = 'report';
  const NotificationTarget.invitations()
    : _page = 'invitations',
      reportId = null;
  const NotificationTarget.joined() : _page = 'joined', reportId = null;

  /// Reads [encode] or the `target` a push carries. Null when unknown.
  static NotificationTarget? decode(Object? value) => switch (value) {
    'invitations' => const NotificationTarget.invitations(),
    'joined' => const NotificationTarget.joined(),
    String() when value.startsWith('report:') && value.length > 7 =>
      NotificationTarget.report(value.substring(7)),
    _ => null,
  };

  final String _page;
  final String? reportId;

  bool get isJoined => _page == 'joined';

  String encode() => reportId == null ? _page : '$_page:$reportId';

  @override
  bool operator ==(Object other) =>
      other is NotificationTarget && other.encode() == encode();

  @override
  int get hashCode => encode().hashCode;
}

enum NotificationTone { good, bad, soon }

class AppNotification {
  const AppNotification({
    required this.id,
    required this.icon,
    required this.title,
    required this.body,
    required this.time,
    required this.target,
    this.tone = NotificationTone.good,
  });

  final String id;
  final IconData icon;
  final NotificationTone tone;
  final String title;
  final String body;
  final DateTime time;
  final NotificationTarget target;
}

/// A work party the user takes part in and should not forget.
class WorkPartyReminder {
  const WorkPartyReminder(this.id, this.scheduledAt, this.body, this.target);

  final String id;
  final DateTime scheduledAt;
  final String body;
  final NotificationTarget target;
}

typedef CleanupDecisionReceipt = ({
  String attemptId,
  bool approved,
  String note,
  DateTime decidedAt,
});

/// Reads the admin's decision on the evidence a report currently carries.
abstract interface class CleanupDecisionReader {
  Future<CleanupDecisionReceipt?> readDecision(String uid, SavedReport report);
}

typedef NotificationPage = ({
  List<AppNotification> items,

  /// Null when a schedule could not be read; keep the reminders already set.
  List<WorkPartyReminder>? reminders,
  bool incomplete,
});

abstract interface class NotificationFeed {
  Future<NotificationPage> load(String uid);
}

/// Builds the list from documents the account can already read, so nothing
/// extra is stored on the server. Covers the newest page of each source.
class RepositoryNotificationFeed implements NotificationFeed {
  const RepositoryNotificationFeed({
    this.reports,
    this.decisions,
    this.invitations,
    this.enrollments,
    this.now = DateTime.now,
  });

  final ReportRepository? reports;
  final CleanupDecisionReader? decisions;
  final WorkPartyInvitationRepository? invitations;
  final WorkPartyEnrollmentRepository? enrollments;
  final DateTime Function() now;

  static const _soon = Duration(days: 1);

  @override
  Future<NotificationPage> load(String uid) async {
    final items = <AppNotification>[];
    final reminders = <WorkPartyReminder>[];
    var incomplete = false;
    var schedulesKnown = true;
    Future<void> source(
      Future<void> Function() read, {
      bool schedules = false,
    }) async {
      try {
        await read();
      } catch (error) {
        debugPrint('Notification source failed: ${error.runtimeType}');
        incomplete = true;
        if (schedules) schedulesKnown = false;
      }
    }

    var decided = const <SavedReport>[];
    await Future.wait([
      if (reports case final reports?)
        source(schedules: true, () async {
          final page = await reports.listOwn(uid);
          decided = [
            for (final report in page.reports)
              if (report.cleanupEvidence != null &&
                  (report.status == cleanupCompletedStatus ||
                      report.status == cleanupRejectedStatus))
                report,
          ];
          for (final report in page.reports) {
            final action = report.action;
            if (action == null || report.status != actionInProgressStatus) {
              continue;
            }
            reminders.add(
              WorkPartyReminder(
                'own:${report.id}',
                action.scheduledAt,
                '${action.timeZone.formatSchedule(action.scheduledAt)} di ${action.meetingPoint}',
                NotificationTarget.report(report.id),
              ),
            );
          }
        }),
      if (enrollments case final enrollments?)
        source(schedules: true, () async {
          final page = await enrollments.listOwnRegistrations(uid);
          for (final registration in page.registrations) {
            final listing = registration.listing;
            reminders.add(
              WorkPartyReminder(
                'joined:${listing.id}',
                listing.scheduledAt,
                '${listing.schedule} di ${listing.area.label}',
                const NotificationTarget.joined(),
              ),
            );
          }
        }),
      if (invitations case final invitations?)
        source(() async {
          final page = await invitations.listOwnInvitations(uid);
          for (final invitation in page.invitations) {
            final listing = invitation.listing;
            items.add(
              AppNotification(
                id: 'invite:${listing.id}',
                icon: Icons.mail_outline,
                title: 'Undangan kerja bakti',
                body: '${listing.schedule} di ${listing.area.label}',
                time: invitation.invitedAt,
                target: const NotificationTarget.invitations(),
              ),
            );
          }
        }),
    ]);
    if (decisions case final decisions?) {
      await Future.wait([
        for (final report in decided)
          source(() async {
            final decision = await decisions.readDecision(uid, report);
            if (decision == null) return;
            items.add(_decision(report, decision));
          }),
      ]);
    }

    final current = now();
    reminders.removeWhere((item) => !item.scheduledAt.isAfter(current));
    for (final reminder in reminders) {
      final time = reminder.scheduledAt.subtract(_soon);
      if (time.isAfter(current)) continue;
      items.add(
        AppNotification(
          id: 'soon:${reminder.id}',
          icon: Icons.event_outlined,
          tone: NotificationTone.soon,
          title: 'Kerja bakti sebentar lagi',
          body: reminder.body,
          time: time,
          target: reminder.target,
        ),
      );
    }
    items.sort((a, b) => b.time.compareTo(a.time));
    return (
      items: items,
      reminders: schedulesKnown ? reminders : null,
      incomplete: incomplete,
    );
  }

  static AppNotification _decision(
    SavedReport report,
    CleanupDecisionReceipt decision,
  ) => AppNotification(
    id: 'review:${decision.attemptId}',
    icon: decision.approved ? Icons.check_circle_outline : Icons.replay,
    tone: decision.approved ? NotificationTone.good : NotificationTone.bad,
    title: decision.approved
        ? 'Laporanmu selesai'
        : 'Bukti pembersihan ditolak',
    body: decision.approved
        ? 'Bukti untuk laporan ${report.category} disetujui. Terima kasih!'
        : 'Laporan ${report.category}: ${decision.note}',
    time: decision.decidedAt,
    target: NotificationTarget.report(report.id),
  );
}
