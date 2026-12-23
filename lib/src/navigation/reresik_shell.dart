import 'dart:async';
import 'dart:ui' show ImageFilter;

import 'package:flutter/semantics.dart' show SemanticsRole;
import 'package:material_ui/material_ui.dart';

import '../fundraising/fundraising_feed.dart';
import '../fundraising/fundraising_listing.dart';
import '../fundraising/simulated_disbursement.dart';
import '../fundraising/simulated_donation.dart';
import '../fundraising/simulated_donation_history.dart';
import '../fundraising/my_simulated_donations.dart';
import '../notification/app_notification.dart';
import '../notification/notification_center.dart';
import '../notification/notifications_screen.dart';
import '../notification/push_service.dart';
import '../onboarding/feature_guide.dart';
import '../onboarding/intro_setting.dart';
import '../report/my_report_map_screen.dart';
import '../report/my_reports_screen.dart';
import '../report/report.dart';
import '../report/report_cleanup_section.dart';
import '../report/report_detail_screen.dart';
import '../report/report_screen.dart';
import '../sharing/my_joined_work_parties.dart';
import '../sharing/my_work_party_invitations.dart';
import '../sharing/report_sharing_section.dart';
import '../sharing/work_party_enrollment.dart';
import '../sharing/work_party_feed.dart';
import '../sharing/work_party_listing.dart';
import '../sharing/work_party_invitation.dart';
import '../ui/components.dart';
import '../ui/theme.dart';

part 'navigation_bar.dart';

enum _Section {
  home('Beranda', null, Icons.home_outlined, Icons.home),
  map('Peta', 'Titik laporan milikmu', Icons.map_outlined, Icons.map),
  report('Lapor', 'Foto dan tandai lokasinya', Icons.add, Icons.add),
  activities(
    'Aksi Saya',
    'Pantau kontribusimu',
    Icons.favorite_border,
    Icons.favorite,
  ),
  profile('Profil', 'Akunmu di Reresik', Icons.person_outline, Icons.person);

  const _Section(this.title, this.subtitle, this.icon, this.selectedIcon);

  final String title;
  final String? subtitle;
  final IconData icon;
  final IconData selectedIcon;
}

class ReresikShell extends StatefulWidget {
  const ReresikShell({
    super.key,
    required this.profile,
    required this.uid,
    this.reports,
    required this.listings,
    this.enrollments,
    this.fundraisingListings,
    this.donations,
    this.donationHistory,
    this.disbursements,
    this.notifications,
    this.push,
    this.intro,
    this.onOpenAdmin,
    this.onRetryAdmin,
    required this.listingId,
    required this.onSelectListing,
  });

  final Widget profile;
  final String uid;
  final ReportServices? reports;
  final WorkPartyListingRepository? listings;
  final WorkPartyEnrollmentRepository? enrollments;
  final FundraisingListingRepository? fundraisingListings;
  final SimulatedDonationRepository? donations;
  final SimulatedDonationHistoryRepository? donationHistory;
  final SimulatedDisbursementRepository? disbursements;
  final NotificationFeed? notifications;
  final PushService? push;
  final IntroSetting? intro;
  final VoidCallback? onOpenAdmin;
  final VoidCallback? onRetryAdmin;
  final String? listingId;
  final ValueChanged<String?> onSelectListing;

  @override
  State<ReresikShell> createState() => _ReresikShellState();
}

class _ReresikShellState extends State<ReresikShell> {
  final _guide = GlobalKey<FeatureGuideState>();
  _Section _section = _Section.home;
  String? _detailId;
  bool _mapVisited = false;
  bool _showJoined = false;
  bool _showInvitations = false;
  bool _showDonations = false;
  bool _showNotifications = false;
  NotificationCenter? _notifications;
  AppLifecycleListener? _lifecycle;
  String? _fundraisingListingId;
  final _sharing = <String, ReportSharingState>{};
  final _cleanupAttempts = <String, CleanupEvidenceAttempt>{};

  @override
  void initState() {
    super.initState();
    _startNotifications();
  }

  void _startNotifications() {
    if (widget.push case final push?) {
      push.received.addListener(_pushReceived);
      push.tapped.addListener(_pushTapped);
      unawaited(push.register(widget.uid));
    }
    if (widget.notifications case final feed?) {
      final center = NotificationCenter(widget.uid, feed, widget.push);
      _notifications = center;
      _lifecycle = AppLifecycleListener(onResume: center.refreshIfStale);
      unawaited(center.refresh());
    }
    // The tap that launched the app came before this shell existed.
    WidgetsBinding.instance.addPostFrameCallback((_) => _pushTapped());
  }

  void _stopNotifications(PushService? push) {
    push?.received.removeListener(_pushReceived);
    push?.tapped.removeListener(_pushTapped);
    _lifecycle?.dispose();
    _lifecycle = null;
    _notifications?.dispose();
    _notifications = null;
  }

  void _pushReceived() => unawaited(_notifications?.refresh());

  void _pushTapped() {
    final push = widget.push;
    final tap = push?.tapped.value;
    if (!mounted || push == null || tap == null) return;
    push.tapped.value = null;
    // Sent to an account that is no longer the one signed in.
    if (tap.uid != widget.uid) return;
    _openTarget(tap.target);
    unawaited(_notifications?.refresh());
  }

  void _openTarget(NotificationTarget target) {
    if (target.reportId case final id?) {
      _openReport(id);
      return;
    }
    _select(_Section.activities);
    setState(() {
      _showJoined = target.isJoined;
      _showInvitations = !target.isJoined;
    });
  }

  void _openNotifications() {
    setState(() => _showNotifications = true);
    unawaited(_notifications?.refreshIfStale());
  }

  /// Unread marks stay visible while reading and clear on the way out.
  void _leaveNotifications() {
    if (!_showNotifications) return;
    _showNotifications = false;
    unawaited(_notifications?.markAllSeen());
  }

  @override
  void didUpdateWidget(ReresikShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.uid != widget.uid ||
        oldWidget.notifications != widget.notifications ||
        oldWidget.push != widget.push) {
      _showNotifications = false;
      _stopNotifications(oldWidget.push);
      _startNotifications();
    }
    if (oldWidget.uid != widget.uid || oldWidget.listings != widget.listings) {
      _disposeSharing();
    }
    if (oldWidget.uid != widget.uid || oldWidget.reports != widget.reports) {
      _disposeCleanupAttempts();
    }
    if (oldWidget.uid != widget.uid) {
      _detailId = null;
      _showJoined = false;
      _showInvitations = false;
      _showDonations = false;
      _fundraisingListingId = null;
    }
  }

  @override
  void dispose() {
    _stopNotifications(widget.push);
    _disposeSharing();
    _disposeCleanupAttempts();
    super.dispose();
  }

  void _disposeSharing() {
    for (final state in _sharing.values) {
      state.dispose();
    }
    _sharing.clear();
  }

  void _disposeCleanupAttempts() {
    for (final attempt in _cleanupAttempts.values) {
      attempt.dispose();
    }
    _cleanupAttempts.clear();
  }

  void _select(_Section section) {
    if (section == _section &&
        _detailId == null &&
        !_showInvitations &&
        !_showDonations &&
        !_showNotifications &&
        _fundraisingListingId == null) {
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    _leaveNotifications();
    setState(() {
      _section = section;
      _detailId = null;
      _showJoined = false;
      _showInvitations = false;
      _showDonations = false;
      _fundraisingListingId = null;
      if (section == _Section.map) _mapVisited = true;
    });
  }

  void _openReport(String id, {_Section from = _Section.activities}) {
    FocusManager.instance.primaryFocus?.unfocus();
    _leaveNotifications();
    setState(() {
      _section = from;
      _detailId = id;
      _showJoined = false;
      _showInvitations = false;
      _showDonations = false;
      _fundraisingListingId = null;
    });
  }

  void _openFundraising(String id) {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _section = _Section.home;
      _detailId = null;
      _fundraisingListingId = id;
    });
  }

  void _openFundraisingFromDonations(String id) {
    setState(() => _showDonations = false);
    _openFundraising(id);
  }

  @override
  Widget build(BuildContext context) {
    final reporting = _section == _Section.report;
    final showingDetail = _detailId != null;
    final showingListing =
        _section == _Section.home && widget.listingId != null;
    final showingFundraising =
        _section == _Section.home &&
        _fundraisingListingId != null &&
        !showingListing;
    final notifications = _notifications;
    final showingHome =
        _section == _Section.home && !showingListing && !showingFundraising;
    final showingNotifications = showingHome && _showNotifications;
    final showingMap = _section == _Section.map && !showingDetail;
    final repository = widget.reports?.repository;
    return PopScope<Object?>(
      canPop:
          !showingDetail &&
          !showingListing &&
          !showingFundraising &&
          !showingNotifications,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_guide.currentState?.dismiss() ?? false) return;
        if (showingDetail) _select(_section);
        if (showingListing) widget.onSelectListing(null);
        if (showingFundraising || showingNotifications) {
          _select(_Section.home);
        }
      },
      child: FeatureGuide(
        key: _guide,
        setting: widget.intro,
        guide: showingDetail
            ? 'detail'
            : switch (_section) {
                _Section.home =>
                  showingHome && !showingNotifications ? 'beranda' : null,
                _Section.map => 'peta',
                _Section.report => 'lapor',
                _Section.activities =>
                  _showJoined || _showInvitations || _showDonations
                      ? null
                      : 'aksi',
                _Section.profile => 'profil',
              },
        child: Scaffold(
          extendBody: true,
          appBar: AppBar(
            flexibleSpace: const HeaderBackground(),
            actions: [
              if (widget.onRetryAdmin != null)
                TextButton(
                  style: TextButton.styleFrom(foregroundColor: Colors.white),
                  onPressed: widget.onRetryAdmin,
                  child: const Text('Coba cek akses admin'),
                ),
              if (widget.onOpenAdmin != null)
                TextButton(
                  style: TextButton.styleFrom(foregroundColor: Colors.white),
                  onPressed: widget.onOpenAdmin,
                  child: const Text('Admin'),
                ),
              if (notifications != null &&
                  showingHome &&
                  !showingDetail &&
                  !showingNotifications)
                GuideTarget(
                  'bell',
                  child: NotificationBell(
                    center: notifications,
                    onPressed: _openNotifications,
                  ),
                ),
            ],
            title: showingDetail
                ? const HeaderTitle('Detail laporan')
                : showingListing
                ? const HeaderTitle('Aksi terbuka')
                : showingFundraising
                ? const HeaderTitle('Galang dana terbuka')
                : showingNotifications
                ? const HeaderTitle('Notifikasi')
                : HeaderTitle(_section.title, subtitle: _section.subtitle),
            leading: showingNotifications
                ? IconButton(
                    icon: const BackButtonIcon(),
                    tooltip: 'Tutup notifikasi',
                    onPressed: () => _select(_Section.home),
                  )
                : showingFundraising
                ? IconButton(
                    icon: const BackButtonIcon(),
                    tooltip: 'Tutup ringkasan kampanye',
                    onPressed: () => _select(_Section.home),
                  )
                : showingListing
                ? IconButton(
                    icon: const BackButtonIcon(),
                    tooltip: 'Tutup aksi terbuka',
                    onPressed: () => widget.onSelectListing(null),
                  )
                : showingDetail
                ? IconButton(
                    icon: const BackButtonIcon(),
                    tooltip: _section == _Section.map
                        ? 'Kembali ke peta'
                        : 'Kembali ke daftar laporan',
                    onPressed: () => _select(_section),
                  )
                : null,
          ),
          body: SafeArea(
            // Pages add the bar height themselves, so they can scroll behind it.
            bottom: false,
            child: IndexedStack(
              index: reporting ? 1 : (showingMap ? 2 : 0),
              children: [
                _buildSection(context),
                TickerMode(
                  enabled: reporting,
                  child: ExcludeFocus(
                    excluding: !reporting,
                    child: ReportScreen(
                      uid: widget.uid,
                      active: reporting,
                      services: widget.reports,
                      onViewReport: _openReport,
                    ),
                  ),
                ),
                if (_mapVisited)
                  TickerMode(
                    enabled: showingMap,
                    child: ExcludeFocus(
                      excluding: !showingMap,
                      child: MyReportMapScreen(
                        key: ValueKey((widget.uid, repository)),
                        uid: widget.uid,
                        repository: repository,
                        onOpenReport: (id) =>
                            _openReport(id, from: _Section.map),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          bottomNavigationBar: _ReresikNavigationBar(
            selected: _section,
            onSelected: _select,
          ),
        ),
      ),
    );
  }

  Widget _buildSection(BuildContext context) {
    final repository = widget.reports?.repository;
    final listings = widget.listings;
    final id = _detailId;
    if (repository != null && id != null) {
      return ReportDetailScreen(
        key: ValueKey((widget.uid, widget.reports, listings, id)),
        uid: widget.uid,
        reportId: id,
        repository: repository,
        evidenceServices: widget.reports,
        cleanupAttempt: () =>
            _cleanupAttempts.putIfAbsent(id, CleanupEvidenceAttempt.new),
        enrollments: widget.enrollments,
        fundraisingListings: widget.fundraisingListings,
        disbursements: widget.disbursements,
        sharing: listings == null
            ? null
            : () => _sharing.putIfAbsent(
                id,
                () => ReportSharingState(listings, widget.uid, id),
              ),
      );
    }
    if (_section == _Section.activities) {
      if (_showDonations && widget.donationHistory != null) {
        return MySimulatedDonations(
          key: ValueKey((widget.uid, widget.donationHistory)),
          uid: widget.uid,
          repository: widget.donationHistory!,
          onBack: () => setState(() => _showDonations = false),
          onOpen: _openFundraisingFromDonations,
        );
      }
      final invitations = listings is WorkPartyInvitationRepository
          ? listings as WorkPartyInvitationRepository
          : null;
      final enrollments = widget.enrollments;
      if (_showInvitations && invitations != null) {
        return MyWorkPartyInvitations(
          key: ValueKey((widget.uid, invitations, enrollments)),
          uid: widget.uid,
          repository: invitations,
          enrollments: enrollments,
          privateEnrollments:
              enrollments is WorkPartyPrivateEnrollmentRepository
              ? enrollments as WorkPartyPrivateEnrollmentRepository
              : null,
          onOpenReports: () => setState(() => _showInvitations = false),
        );
      }
      if (_showJoined) {
        return MyJoinedWorkParties(
          key: ValueKey((widget.uid, widget.enrollments)),
          uid: widget.uid,
          repository: widget.enrollments,
          onOpenReports: () => setState(() => _showJoined = false),
        );
      }
      return MyReportsScreen(
        key: ValueKey((widget.uid, repository)),
        uid: widget.uid,
        repository: repository,
        onOpenReport: _openReport,
        onOpenJoined: () => setState(() => _showJoined = true),
        onOpenInvitations: invitations == null
            ? null
            : () => setState(() => _showInvitations = true),
        onOpenDonations: widget.donationHistory == null
            ? null
            : () => setState(() => _showDonations = true),
      );
    }
    if (widget.listingId case final listingId? when _section == _Section.home) {
      return WorkPartyListingDetail(
        key: ValueKey((widget.uid, listings, widget.enrollments, listingId)),
        repository: listings,
        enrollments: widget.enrollments,
        uid: widget.uid,
        id: listingId,
      );
    }
    if (_fundraisingListingId case final listingId?
        when _section == _Section.home && widget.fundraisingListings != null) {
      return FundraisingListingDetail(
        key: ValueKey((widget.uid, widget.fundraisingListings, listingId)),
        repository: widget.fundraisingListings!,
        id: listingId,
        donations: widget.donations,
        uid: widget.uid,
      );
    }
    if (_notifications case final center?
        when _section == _Section.home && _showNotifications) {
      return NotificationsScreen(
        uid: widget.uid,
        center: center,
        push: widget.push,
        onOpen: _openTarget,
      );
    }
    return ListView(
      padding: pagePadding(context),
      children: switch (_section) {
        _Section.home => [
          Text('Reresik', style: Theme.of(context).textTheme.headlineMedium),
          const SizedBox(height: 8),
          const Text('Bersih bersama, mulai dari kita.'),
          const SizedBox(height: 24),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: FilledButton.icon(
              onPressed: () => _select(_Section.report),
              icon: const Icon(Icons.add_a_photo_outlined),
              label: const Text('Buat laporan'),
            ),
          ),
          if (listings != null) ...[
            const SizedBox(height: 24),
            WorkPartyFeed(
              key: ValueKey((widget.uid, listings)),
              repository: listings,
              onOpen: widget.onSelectListing,
            ),
          ],
          if (widget.fundraisingListings case final fundraising?) ...[
            const SizedBox(height: 24),
            FundraisingFeed(
              key: ValueKey((widget.uid, fundraising)),
              repository: fundraising,
              onOpen: _openFundraising,
            ),
          ],
        ],
        _Section.map || _Section.report || _Section.activities => [],
        _Section.profile => [widget.profile],
      },
    );
  }
}
