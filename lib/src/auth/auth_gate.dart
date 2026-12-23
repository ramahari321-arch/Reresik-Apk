import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../account/account_summary.dart';
import '../account/profile_screen.dart';
import '../fundraising/fundraising_listing.dart';
import '../fundraising/simulated_donation.dart';
import '../fundraising/simulated_donation_history.dart';
import '../fundraising/simulated_disbursement.dart';
import '../navigation/reresik_shell.dart';
import '../notification/app_notification.dart';
import '../notification/push_service.dart';
import '../onboarding/intro_setting.dart';
import '../onboarding/onboarding_screen.dart';
import '../report/admin_cleanup_screen.dart';
import '../report/cleanup_review.dart';
import '../report/report.dart';
import '../sharing/work_party_enrollment.dart';
import '../sharing/work_party_listing.dart';
import '../ui/theme_mode_setting.dart';
import 'auth_screen.dart';
import 'auth_service.dart';

class AuthGate extends StatefulWidget {
  const AuthGate({
    super.key,
    required this.auth,
    this.themeMode,
    this.intro,
    required this.reports,
    required this.listings,
    this.enrollments,
    this.fundraisingListings,
    this.donations,
    this.donationHistory,
    this.disbursements,
    this.notifications,
    this.push,
    this.summary,
    required this.listingId,
    required this.onSelectListing,
  });

  final AuthService auth;
  final ThemeModeSetting? themeMode;
  final IntroSetting? intro;
  final ReportServices? reports;
  final WorkPartyListingRepository? listings;
  final WorkPartyEnrollmentRepository? enrollments;
  final FundraisingListingRepository? fundraisingListings;
  final SimulatedDonationRepository? donations;
  final SimulatedDonationHistoryRepository? donationHistory;
  final SimulatedDisbursementRepository? disbursements;
  final NotificationFeed? notifications;
  final PushService? push;
  final AccountSummaryLoader? summary;
  final String? listingId;
  final ValueChanged<String?> onSelectListing;

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  late final _users = widget.auth.users;
  AdminAuth? get _adminAuth =>
      widget.auth is AdminAuth ? widget.auth as AdminAuth : null;
  StreamSubscription<String?>? _tokens;
  bool _submitting = false;

  // A shared link opens its invitation first; the introduction can wait.
  late bool _introduce =
      widget.intro?.onboarded == false && widget.listingId == null;
  String? _adminUid;
  bool _adminOpen = false;
  bool _refreshing = false;
  bool _claimFailed = false;
  int _epoch = 0;
  int _accountEpoch = 0;
  int _tokenRevision = 0;
  String? _tokenUid;
  ({PendingCleanup item, CleanupReviewIntent intent})? _pendingDecision;

  @override
  void initState() {
    super.initState();
    _tokens = _adminAuth?.tokenUsers.listen(
      _tokenChanged,
      onError: (Object _) {
        if (!mounted) return;
        setState(() {
          _epoch++;
          _refreshing = false;
          _adminUid = null;
          _claimFailed = _tokenUid != null;
        });
      },
    );
  }

  @override
  void dispose() {
    _epoch++;
    unawaited(_tokens?.cancel());
    super.dispose();
  }

  void _closeAdmin() {
    if (!mounted) return;
    setState(() {
      _epoch++;
      _adminOpen = false;
    });
  }

  Future<void> _tokenChanged(String? uid) async {
    if (!mounted) return;
    _tokenRevision++;
    if (uid != _tokenUid || uid == null) {
      setState(() {
        _accountEpoch++;
        _epoch++;
        _tokenUid = uid;
        _adminUid = null;
        _adminOpen = false;
        _refreshing = false;
        _claimFailed = false;
        _pendingDecision = null;
        _roleCheckedAt = null;
      });
    }
    if (uid == null || _refreshing) return;
    await _checkClaim(uid);
  }

  DateTime? _roleCheckedAt;

  /// A role granted after sign-in only reaches the app with a new token, which
  /// Firebase otherwise fetches once an hour. Fetch one when Profil opens.
  Future<void> _lookForNewRole(String uid) async {
    final last = _roleCheckedAt;
    if (_adminAuth == null ||
        _adminUid == uid ||
        _refreshing ||
        last != null &&
            DateTime.now().difference(last) < const Duration(minutes: 1)) {
      return;
    }
    _roleCheckedAt = DateTime.now();
    try {
      final allowed = await _adminAuth!.hasAdminClaim(uid, refresh: true);
      // The new token usually announces itself; this covers when it did not.
      if (allowed && mounted && _adminUid != uid) await _checkClaim(uid);
    } catch (error) {
      debugPrint('Role check skipped: ${error.runtimeType}');
    }
  }

  Future<void> _checkClaim(
    String uid, {
    bool refresh = false,
    bool open = false,
  }) async {
    if (_tokenUid != uid || _adminAuth?.currentUid != uid || _refreshing) {
      return;
    }
    setState(() {
      _epoch++;
      _refreshing = refresh;
      _adminUid = null;
      _claimFailed = false;
    });
    final epoch = _epoch;
    final tokenRevisionAtStart = _tokenRevision;
    bool current() =>
        mounted && _epoch == epoch && _adminAuth?.currentUid == uid;
    try {
      var allowed = await _adminAuth!.hasAdminClaim(uid, refresh: refresh);
      if (refresh && _tokenRevision != tokenRevisionAtStart && current()) {
        // Forced refresh can emit an ID-token event. Read latest cached claims
        // without triggering another refresh.
        int revision;
        do {
          revision = _tokenRevision;
          allowed = await _adminAuth!.hasAdminClaim(uid);
        } while (current() && revision != _tokenRevision);
      }
      if (!current()) return;
      setState(() {
        _refreshing = false;
        if (allowed) {
          _adminUid = uid;
          _adminOpen = _adminOpen || open || _pendingDecision != null;
        } else {
          _adminOpen = false;
          _pendingDecision = null;
        }
      });
    } catch (_) {
      if (current()) {
        setState(() {
          _refreshing = false;
          _claimFailed = true;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<ReresikUser?>(
      stream: _users,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Scaffold(
            body: Center(
              child: Text('Sesi gagal dimuat. Buka ulang aplikasi.'),
            ),
          );
        }
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        final user = snapshot.data;
        if (user != null && !_submitting) {
          if (_introduce) {
            return OnboardingScreen(
              uid: user.uid,
              push: widget.push,
              onDone: () {
                unawaited(widget.intro?.finishOnboarding());
                setState(() => _introduce = false);
              },
            );
          }
          final reports = widget.reports?.repository;
          final adminAllowed =
              _adminUid == user.uid && _adminAuth?.currentUid == user.uid;
          final shell = ReresikShell(
            key: ValueKey((user.uid, _accountEpoch)),
            userName: user.name,
            profile: (summary) => ProfileScreen(
              user: user,
              auth: widget.auth,
              summary: summary,
              themeMode: widget.themeMode,
              intro: widget.intro,
              push: widget.push,
              onOpened: () => _lookForNewRole(user.uid),
              onOpenAdmin: reports is CleanupReviewRepository && adminAllowed
                  ? () => _checkClaim(user.uid, refresh: true, open: true)
                  : null,
              onRetryAdmin:
                  reports is CleanupReviewRepository &&
                      _claimFailed &&
                      _tokenUid == user.uid
                  ? () => _checkClaim(user.uid, refresh: true, open: true)
                  : null,
            ),
            summary: widget.summary,
            uid: user.uid,
            reports: widget.reports,
            listings: widget.listings,
            enrollments: widget.enrollments,
            fundraisingListings: widget.fundraisingListings,
            donations: widget.donations,
            donationHistory: widget.donationHistory,
            disbursements: widget.disbursements,
            notifications: widget.notifications,
            push: widget.push,
            intro: widget.intro,
            listingId: widget.listingId,
            onSelectListing: widget.onSelectListing,
          );
          final epoch = _epoch;
          bool isCurrent() =>
              mounted &&
              _epoch == epoch &&
              _adminOpen &&
              _adminUid == user.uid &&
              _adminAuth?.currentUid == user.uid;
          return Stack(
            children: [
              Offstage(
                offstage: _adminOpen && adminAllowed,
                child: ExcludeFocus(
                  excluding: _adminOpen && adminAllowed,
                  child: shell,
                ),
              ),
              if (reports is CleanupReviewRepository && isCurrent())
                Positioned.fill(
                  child: AdminCleanupScreen(
                    key: ValueKey(epoch),
                    uid: user.uid,
                    reviews: reports as CleanupReviewRepository,
                    disbursements: widget.disbursements,
                    intro: widget.intro,
                    isCurrent: isCurrent,
                    onClose: _closeAdmin,
                    onDenied: ({required bool reloadQueue}) =>
                        _recheckDenied(user.uid, reloadQueue: reloadQueue),
                    pendingDecision: _pendingDecision,
                    onPendingDecision: (decision) {
                      if (isCurrent()) _pendingDecision = decision;
                    },
                  ),
                ),
            ],
          );
        }
        return AuthScreen(
          auth: widget.auth,
          onSubmittingChanged: (value) => setState(() => _submitting = value),
        );
      },
    );
  }

  void _recheckDenied(String uid, {required bool reloadQueue}) {
    // A queue-wide denial can persist even with a valid claim. Avoid a
    // refresh/reload loop; the user can reopen Admin in that case.
    if (!reloadQueue && _pendingDecision == null) _adminOpen = false;
    unawaited(_checkClaim(uid, refresh: true, open: reloadQueue));
  }
}
