import 'package:flutter/foundation.dart';

import '../fundraising/simulated_donation_history.dart';
import '../report/report.dart';
import '../sharing/work_party_enrollment.dart';
import '../sharing/work_party_invitation.dart';

/// A total over the newest page. [more] means older entries were not counted.
typedef Tally = ({int value, bool more});

/// Numbers shown on Beranda, Aksi Saya and Profil. Null while unknown.
@immutable
class AccountSummary {
  const AccountSummary({
    this.reports,
    this.completed,
    this.joined,
    this.joinedIds = const {},
    this.donatedRupiah,
    this.invitations,
  });

  final Tally? reports;
  final Tally? completed;
  final Tally? joined;
  final Set<String> joinedIds;
  final Tally? donatedRupiah;

  /// Invitations the user has not joined yet.
  final Tally? invitations;
}

/// Counts from lists the account can already read; nothing extra is stored.
class AccountSummaryLoader {
  const AccountSummaryLoader({
    this.reports,
    this.enrollments,
    this.invitations,
    this.donations,
  });

  final ReportRepository? reports;
  final WorkPartyEnrollmentRepository? enrollments;
  final WorkPartyInvitationRepository? invitations;
  final SimulatedDonationHistoryRepository? donations;

  /// A source that fails keeps its number from [previous].
  Future<AccountSummary> load(String uid, [AccountSummary? previous]) async {
    final (reportPage, joinedPage, invitationPage, donationPage) = await (
      _read(reports?.listOwn(uid)),
      _read(enrollments?.listOwnRegistrations(uid)),
      _read(invitations?.listOwnInvitations(uid)),
      _read(donations?.list(uid)),
    ).wait;
    final joinedIds = joinedPage == null
        ? previous?.joinedIds ?? const <String>{}
        : {for (final item in joinedPage.registrations) item.listing.id};
    return AccountSummary(
      reports: reportPage == null
          ? previous?.reports
          : (value: reportPage.reports.length, more: reportPage.next != null),
      completed: reportPage == null
          ? previous?.completed
          : (
              value: reportPage.reports
                  .where((report) => report.status == cleanupCompletedStatus)
                  .length,
              more: reportPage.next != null,
            ),
      joined: joinedPage == null
          ? previous?.joined
          : (
              value: joinedPage.registrations.length,
              more: joinedPage.next != null,
            ),
      joinedIds: joinedIds,
      donatedRupiah: donationPage == null
          ? previous?.donatedRupiah
          : (
              value: donationPage.items.fold(
                0,
                (total, item) => total + item.amountRupiah,
              ),
              more: donationPage.next != null,
            ),
      invitations: invitationPage == null
          ? previous?.invitations
          : (
              value: invitationPage.invitations
                  .where((item) => !joinedIds.contains(item.listing.id))
                  .length,
              more: invitationPage.next != null,
            ),
    );
  }

  static Future<T?> _read<T>(Future<T>? page) async {
    try {
      return await page;
    } catch (error) {
      debugPrint('Summary source failed: ${error.runtimeType}');
      return null;
    }
  }
}

/// Latest summary for one signed-in account.
class AccountSummaryNotifier extends ValueNotifier<AccountSummary?> {
  AccountSummaryNotifier(this._uid, this._loader) : super(null);

  final String _uid;
  final AccountSummaryLoader? _loader;
  DateTime? _loadedAt;
  bool _loading = false;
  bool _disposed = false;

  /// The next [refresh] reads again, because the user may have changed data.
  void markStale() => _loadedAt = null;

  Future<void> refresh() async {
    final loader = _loader;
    final last = _loadedAt;
    if (loader == null ||
        _loading ||
        last != null &&
            DateTime.now().difference(last) < const Duration(minutes: 1)) {
      return;
    }
    _loading = true;
    _loadedAt = DateTime.now();
    final summary = await loader.load(_uid, value);
    _loading = false;
    if (!_disposed) value = summary;
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
