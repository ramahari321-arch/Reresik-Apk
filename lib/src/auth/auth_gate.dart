import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../fundraising/fundraising_listing.dart';
import '../fundraising/simulated_donation.dart';
import '../fundraising/simulated_donation_history.dart';
import '../fundraising/simulated_disbursement.dart';
import '../navigation/reresik_shell.dart';
import '../notification/app_notification.dart';
import '../notification/push_service.dart';
import '../onboarding/feature_guide.dart';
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
      });
    }
    if (uid == null || _refreshing) return;
    await _checkClaim(uid);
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
            profile: _AccountPanel(
              user: user,
              auth: widget.auth,
              themeMode: widget.themeMode,
              intro: widget.intro,
              push: widget.push,
            ),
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
            onOpenAdmin: reports is CleanupReviewRepository && adminAllowed
                ? () => _checkClaim(user.uid, refresh: true, open: true)
                : null,
            onRetryAdmin:
                reports is CleanupReviewRepository &&
                    _claimFailed &&
                    _tokenUid == user.uid
                ? () => _checkClaim(user.uid, refresh: true, open: true)
                : null,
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

class _AccountPanel extends StatefulWidget {
  const _AccountPanel({
    required this.user,
    required this.auth,
    required this.themeMode,
    required this.intro,
    required this.push,
  });

  final ReresikUser user;
  final AuthService auth;
  final ThemeModeSetting? themeMode;
  final IntroSetting? intro;
  final PushService? push;

  @override
  State<_AccountPanel> createState() => _AccountPanelState();
}

class _AccountPanelState extends State<_AccountPanel> {
  bool _busy = false;

  Future<void> _copyAccountCode() async {
    var message = 'Kode akun disalin.';
    try {
      await Clipboard.setData(ClipboardData(text: widget.user.uid));
    } catch (_) {
      message = 'Kode akun tidak dapat disalin.';
    }
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> _replayIntroduction() async {
    final navigator = Navigator.of(context);
    await navigator.push(
      MaterialPageRoute<void>(
        builder: (_) => OnboardingScreen(
          uid: widget.user.uid,
          onDone: navigator.pop,
          doneLabel: 'Selesai',
        ),
      ),
    );
    await widget.intro?.resetGuides();
  }

  Future<void> _signOut() async {
    setState(() => _busy = true);
    try {
      // While still signed in: the rules only let the owner remove a device.
      await widget.push?.unregister(widget.user.uid);
      await widget.auth.signOut();
    } catch (_) {
      unawaited(widget.push?.register(widget.user.uid));
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Gagal keluar. Coba lagi.')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.user.name case final name?)
          Text(name, style: Theme.of(context).textTheme.titleLarge),
        Text(widget.user.email),
        const SizedBox(height: 24),
        if (widget.themeMode case final setting?) ...[
          GuideTarget('profil-tema', child: ThemeModePicker(setting: setting)),
          const SizedBox(height: 24),
        ],
        OutlinedButton(
          onPressed: _busy ? null : _copyAccountCode,
          child: const Text('Salin kode akun'),
        ),
        GuideTarget(
          'profil-panduan',
          child: OutlinedButton(
            onPressed: _busy ? null : _replayIntroduction,
            child: const Text('Lihat ulang panduan'),
          ),
        ),
        OutlinedButton(
          onPressed: _busy ? null : _signOut,
          child: const Text('Keluar'),
        ),
      ],
    );
  }
}
