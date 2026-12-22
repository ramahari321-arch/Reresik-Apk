import 'dart:math' as math;

import 'package:flutter/semantics.dart' show SemanticsRole;
import 'package:material_ui/material_ui.dart';

import '../fundraising/fundraising_feed.dart';
import '../fundraising/fundraising_listing.dart';
import '../fundraising/simulated_disbursement.dart';
import '../fundraising/simulated_donation.dart';
import '../fundraising/simulated_donation_history.dart';
import '../fundraising/my_simulated_donations.dart';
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

enum _Section {
  home('Beranda', Icons.home_outlined),
  map('Peta', Icons.map_outlined),
  report('Lapor', Icons.add_a_photo_outlined),
  activities('Aksi Saya', Icons.volunteer_activism_outlined),
  profile('Profil', Icons.person_outline);

  const _Section(this.title, this.icon);

  final String title;
  final IconData icon;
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
  final VoidCallback? onOpenAdmin;
  final VoidCallback? onRetryAdmin;
  final String? listingId;
  final ValueChanged<String?> onSelectListing;

  @override
  State<ReresikShell> createState() => _ReresikShellState();
}

class _ReresikShellState extends State<ReresikShell> {
  _Section _section = _Section.home;
  String? _detailId;
  bool _mapVisited = false;
  bool _showJoined = false;
  bool _showInvitations = false;
  bool _showDonations = false;
  String? _fundraisingListingId;
  final _sharing = <String, ReportSharingState>{};
  final _cleanupAttempts = <String, CleanupEvidenceAttempt>{};

  @override
  void didUpdateWidget(ReresikShell oldWidget) {
    super.didUpdateWidget(oldWidget);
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
        _fundraisingListingId == null) {
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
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
    final showingMap = _section == _Section.map && !showingDetail;
    final repository = widget.reports?.repository;
    return PopScope<Object?>(
      canPop: !showingDetail && !showingListing && !showingFundraising,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (showingDetail) _select(_section);
        if (showingListing) widget.onSelectListing(null);
        if (showingFundraising) _select(_Section.home);
      },
      child: Scaffold(
        appBar: AppBar(
          actions: [
            if (widget.onRetryAdmin != null)
              TextButton(
                onPressed: widget.onRetryAdmin,
                child: const Text('Coba cek akses admin'),
              ),
            if (widget.onOpenAdmin != null)
              TextButton(
                onPressed: widget.onOpenAdmin,
                child: const Text('Admin'),
              ),
          ],
          title: Text(
            showingDetail
                ? 'Detail laporan'
                : showingListing
                ? 'Aksi terbuka'
                : showingFundraising
                ? 'Galang dana terbuka'
                : _section.title,
          ),
          leading: showingFundraising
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
                      onOpenReport: (id) => _openReport(id, from: _Section.map),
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
    return ListView(
      padding: const EdgeInsets.all(24),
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

class _ReresikNavigationBar extends StatelessWidget {
  const _ReresikNavigationBar({
    required this.selected,
    required this.onSelected,
  });

  static const double _iconTop = 10;
  static const double _iconHeight = 32;

  final _Section selected;
  final ValueChanged<_Section> onSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Material(
      key: const ValueKey('reresik-navigation-bar'),
      color: colors.surfaceContainer,
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 80,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final slotWidth = constraints.maxWidth / _Section.values.length;

              return Stack(
                children: [
                  AnimatedPositionedDirectional(
                    duration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 220),
                    curve: Curves.easeOutCubic,
                    start: slotWidth * selected.index,
                    top: _iconTop,
                    width: slotWidth,
                    child: Center(
                      child: DecoratedBox(
                        key: const ValueKey('navigation-selection-indicator'),
                        decoration: ShapeDecoration(
                          color: colors.secondaryContainer,
                          shape: const StadiumBorder(),
                        ),
                        child: SizedBox(
                          width: math.min(64, slotWidth * .94),
                          height: _iconHeight,
                        ),
                      ),
                    ),
                  ),
                  Positioned.fill(
                    child: Semantics(
                      role: SemanticsRole.tabBar,
                      explicitChildNodes: true,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final section in _Section.values)
                            Expanded(
                              child: _NavigationTab(
                                section: section,
                                selected: section == selected,
                                onTap: () => onSelected(section),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _NavigationTab extends StatelessWidget {
  const _NavigationTab({
    required this.section,
    required this.selected,
    required this.onTap,
  });

  final _Section section;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isReport = section == _Section.report;
    final icon = Icon(
      section.icon,
      color: isReport ? const Color(0xFF3B2D00) : theme.colorScheme.onSurface,
    );

    return Semantics(
      role: SemanticsRole.tab,
      selected: selected,
      child: InkWell(
        onTap: onTap,
        splashFactory: NoSplash.splashFactory,
        highlightColor: Colors.transparent,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            2,
            _ReresikNavigationBar._iconTop,
            2,
            0,
          ),
          child: Column(
            children: [
              SizedBox(
                height: _ReresikNavigationBar._iconHeight,
                child: Center(
                  child: isReport
                      ? DecoratedBox(
                          decoration: const ShapeDecoration(
                            color: Color(0xFFFFD86B),
                            shape: StadiumBorder(),
                          ),
                          child: SizedBox(
                            width: 48,
                            height: double.infinity,
                            child: icon,
                          ),
                        )
                      : icon,
                ),
              ),
              const SizedBox(height: 4),
              MediaQuery.withClampedTextScaling(
                maxScaleFactor: 1.3,
                child: Text(
                  section.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelMedium,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
