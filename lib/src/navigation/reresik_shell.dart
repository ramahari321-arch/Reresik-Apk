import 'dart:async';
import 'dart:ui' show ImageFilter;

import 'package:flutter/foundation.dart';
import 'package:flutter/semantics.dart' show SemanticsRole;
import 'package:material_ui/material_ui.dart';

import '../account/account_summary.dart';
import '../fundraising/fundraising_feed.dart';
import '../fundraising/fundraising_listing.dart';
import '../fundraising/simulated_disbursement.dart';
import '../fundraising/simulated_donation.dart';
import '../fundraising/simulated_donation_history.dart';
import '../fundraising/my_simulated_donations.dart';
import '../home/home_screen.dart';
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
import '../ui/format.dart';
import '../ui/theme.dart';
import 'activity_view.dart';
import '../ui/tab_strip.dart';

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
    this.summary,
    this.userName,
    required this.listingId,
    required this.onSelectListing,
  });

  final Widget Function(ValueListenable<AccountSummary?> summary) profile;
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
  final AccountSummaryLoader? summary;
  final String? userName;
  final String? listingId;
  final ValueChanged<String?> onSelectListing;

  @override
  State<ReresikShell> createState() => _ReresikShellState();
}

class _Refresh extends ChangeNotifier {
  void fire() => notifyListeners();
}

class _ReresikShellState extends State<ReresikShell> {
  final _guide = GlobalKey<FeatureGuideState>();
  _Section _section = _Section.home;
  String? _detailId;
  bool _mapVisited = false;
  ActivityView _activity = ActivityView.reports;
  final _activityRefresh = _Refresh();
  late AccountSummaryNotifier _summary;
  bool _showNotifications = false;
  NotificationCenter? _notifications;
  AppLifecycleListener? _lifecycle;
  String? _fundraisingListingId;
  final _sharing = <String, ReportSharingState>{};
  final _cleanupAttempts = <String, CleanupEvidenceAttempt>{};

  @override
  void initState() {
    super.initState();
    _startSummary();
    _startNotifications();
  }

  void _startSummary() {
    _summary = AccountSummaryNotifier(widget.uid, widget.summary);
    unawaited(_summary.refresh());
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
    _openActivities(
      target.isJoined ? ActivityView.joined : ActivityView.invitations,
    );
  }

  void _openActivities(ActivityView view) {
    _select(_Section.activities);
    setState(() => _activity = view);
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
    if (oldWidget.uid != widget.uid || oldWidget.summary != widget.summary) {
      _summary.dispose();
      _startSummary();
    } else if (oldWidget.listingId != null && widget.listingId == null) {
      _summary.markStale(); // The user may have joined there.
      unawaited(_summary.refresh());
    }
    if (oldWidget.uid != widget.uid || oldWidget.listings != widget.listings) {
      _disposeSharing();
    }
    if (oldWidget.uid != widget.uid || oldWidget.reports != widget.reports) {
      _disposeCleanupAttempts();
    }
    if (oldWidget.uid != widget.uid) {
      _detailId = null;
      _activity = ActivityView.reports;
      _fundraisingListingId = null;
    }
  }

  @override
  void dispose() {
    _summary.dispose();
    _activityRefresh.dispose();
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
        _activity == ActivityView.reports &&
        !_showNotifications &&
        _fundraisingListingId == null) {
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    _leaveNotifications();
    if (_section == _Section.report ||
        _section == _Section.activities ||
        _detailId != null ||
        _fundraisingListingId != null) {
      _summary.markStale(); // Those pages can change the totals.
    }
    if (section != _Section.map && section != _Section.report) {
      unawaited(_summary.refresh());
    }
    setState(() {
      _section = section;
      _detailId = null;
      _activity = ActivityView.reports;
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
      _activity = ActivityView.reports;
      _fundraisingListingId = null;
    });
  }

  void _openFundraising(String id) {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _section = _Section.home;
      _detailId = null;
      _activity = ActivityView.reports;
      _fundraisingListingId = id;
    });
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
                  _activity == ActivityView.reports ? 'aksi' : null,
                _Section.profile => 'profil',
              },
        child: Scaffold(
          extendBody: true,
          appBar: AppBar(
            actions: [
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
              if (showingNotifications && notifications != null)
                ListenableBuilder(
                  listenable: notifications,
                  builder: (context, _) => TextButton(
                    onPressed: notifications.unread == 0
                        ? null
                        : notifications.markAllSeen,
                    child: const Text('Tandai dibaca'),
                  ),
                ),
              if (_section == _Section.activities && !showingDetail)
                IconButton(
                  tooltip: 'Segarkan',
                  icon: const Icon(Icons.refresh),
                  onPressed: () {
                    _activityRefresh.fire();
                    _summary.markStale();
                    unawaited(_summary.refresh());
                  },
                ),
              const SizedBox(width: 8),
            ],
            title: showingDetail
                ? const HeaderTitle('Detail laporan')
                : showingListing
                ? const HeaderTitle('Aksi terbuka')
                : showingFundraising
                ? const HeaderTitle('Galang dana terbuka')
                : showingNotifications && notifications != null
                ? ListenableBuilder(
                    listenable: notifications,
                    builder: (context, _) => HeaderTitle(
                      'Notifikasi',
                      subtitle: notifications.unread == 0
                          ? 'Semua sudah dibaca'
                          : '${notifications.unread} belum dibaca',
                    ),
                  )
                : showingHome
                ? _Greeting(widget.userName, key: const ValueKey('page-home'))
                : HeaderTitle(
                    _section.title,
                    subtitle: _section.subtitle,
                    large: _section != _Section.report,
                  ),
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
    if (_section == _Section.activities) return _buildActivities();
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
    if (_section == _Section.profile) return widget.profile(_summary);
    if (_section != _Section.home) return const SizedBox.shrink();
    return HomeScreen(
      key: ValueKey((widget.uid, listings, widget.fundraisingListings)),
      listings: listings,
      enrollments: widget.enrollments,
      campaigns: widget.fundraisingListings,
      summary: _summary,
      onOpenListing: widget.onSelectListing,
      onOpenCampaign: _openFundraising,
      onOpenActivities: _openActivities,
      onOpenMap: () => _select(_Section.map),
    );
  }

  Widget _buildActivities() {
    final repository = widget.reports?.repository;
    final listings = widget.listings;
    final enrollments = widget.enrollments;
    final invitations = listings is WorkPartyInvitationRepository
        ? listings as WorkPartyInvitationRepository
        : null;
    final donations = widget.donationHistory;
    final views = [
      ActivityView.reports,
      ActivityView.joined,
      if (donations != null) ActivityView.donations,
      if (invitations != null) ActivityView.invitations,
    ];
    final view = views.contains(_activity) ? _activity : ActivityView.reports;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GuideTarget(
          'aksi-tabs',
          child: ValueListenableBuilder(
            valueListenable: _summary,
            builder: (context, summary, _) => TabStrip<ActivityView>(
              views: views,
              label: (view) => view.label,
              selected: view,
              badges: {
                for (final (view, tally) in [
                  (ActivityView.reports, summary?.reports),
                  (ActivityView.joined, summary?.joined),
                  (ActivityView.invitations, summary?.invitations),
                ])
                  if (tally != null && tally.value > 0)
                    view: '${tally.value}${tally.more ? '+' : ''}',
              },
              onSelected: (view) => setState(() => _activity = view),
            ),
          ),
        ),
        Expanded(
          child: switch (view) {
            ActivityView.reports => MyReportsScreen(
              key: ValueKey((widget.uid, repository)),
              uid: widget.uid,
              repository: repository,
              onOpenReport: _openReport,
              refresh: _activityRefresh,
            ),
            ActivityView.joined => MyJoinedWorkParties(
              key: ValueKey((widget.uid, enrollments)),
              uid: widget.uid,
              repository: enrollments,
              refresh: _activityRefresh,
            ),
            ActivityView.donations => MySimulatedDonations(
              key: ValueKey((widget.uid, donations)),
              uid: widget.uid,
              repository: donations!,
              onOpen: _openFundraising,
              refresh: _activityRefresh,
            ),
            ActivityView.invitations => MyWorkPartyInvitations(
              key: ValueKey((widget.uid, invitations, enrollments)),
              uid: widget.uid,
              repository: invitations!,
              enrollments: enrollments,
              privateEnrollments:
                  enrollments is WorkPartyPrivateEnrollmentRepository
                  ? enrollments as WorkPartyPrivateEnrollmentRepository
                  : null,
              refresh: _activityRefresh,
            ),
          },
        ),
      ],
    );
  }
}

class _Greeting extends StatelessWidget {
  const _Greeting(this.name, {super.key});

  final String? name;

  @override
  Widget build(BuildContext context) => MediaQuery.withClampedTextScaling(
    maxScaleFactor: 1.3,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '${greetingFor(DateTime.now())},',
          style: TextStyle(
            color: ReresikPalette.of(context).mutedText,
            fontSize: 14,
            fontWeight: FontWeight.w400,
          ),
        ),
        Text(
          name ?? 'Warga Reresik',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 26,
            height: 1.2,
            fontWeight: FontWeight.w700,
            letterSpacing: -.6,
          ),
        ),
      ],
    ),
  );
}
