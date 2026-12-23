import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../account/account_summary.dart';
import '../fundraising/fundraising_listing.dart';
import '../navigation/activity_view.dart';
import '../onboarding/feature_guide.dart';
import '../sharing/work_party_card.dart';
import '../sharing/work_party_enrollment.dart';
import '../sharing/work_party_listing.dart';
import '../ui/components.dart';
import '../ui/format.dart';
import '../ui/theme.dart';
import '../sharing/public_card.dart';
import '../ui/count_up.dart';

enum _Kind {
  all('Semua', Icons.tune),
  workParty('Kerja bakti', Icons.groups_outlined),
  fundraising('Galang dana', Icons.volunteer_activism_outlined);

  const _Kind(this.label, this.icon);

  final String label;
  final IconData icon;
}

enum _Order {
  soonest('Paling dekat waktunya'),
  neediest('Paling butuh bantuan');

  const _Order(this.label);

  final String label;
}

/// Open work parties and campaigns, with search and filters over both.
class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    this.listings,
    this.enrollments,
    this.campaigns,
    this.summary,
    required this.onOpenListing,
    required this.onOpenCampaign,
    this.onOpenActivities,
    this.onOpenMap,
  });

  final WorkPartyListingRepository? listings;
  final WorkPartyEnrollmentRepository? enrollments;
  final FundraisingListingRepository? campaigns;
  final ValueListenable<AccountSummary?>? summary;
  final ValueChanged<String> onOpenListing;
  final ValueChanged<String> onOpenCampaign;
  final ValueChanged<ActivityView>? onOpenActivities;
  final VoidCallback? onOpenMap;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _query = TextEditingController();
  _Kind _kind = _Kind.all;
  _Order _order = _Order.soonest;
  List<WorkPartyListing> _listings = [];
  List<FundraisingListing> _campaigns = [];
  Map<String, WorkPartyEnrollment> _enrollments = {};
  Map<String, PublicCard> _cards = {};
  int _generation = 0;
  bool _loading = false;
  bool _listingsFailed = false;
  bool _campaignsFailed = false;
  Timer? _expiration;
  DateTime? _refreshedAt;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _refreshIfStale);
    unawaited(_refresh());
  }

  /// Totals move while the app is in the background.
  void _refreshIfStale() {
    final last = _refreshedAt;
    if (last == null ||
        DateTime.now().difference(last) >= const Duration(minutes: 1)) {
      unawaited(_refresh(keep: true));
    }
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _expiration?.cancel();
    _query.dispose();
    super.dispose();
  }

  /// [keep] leaves the current lists on screen until the new ones arrive.
  Future<void> _refresh({bool keep = false}) async {
    if (_loading || !mounted) return;
    _refreshedAt = DateTime.now();
    _expiration?.cancel();
    setState(() {
      _loading = true;
      _listingsFailed = false;
      _campaignsFailed = false;
      _generation++;
      if (keep) return;
      _listings = [];
      _campaigns = [];
      _enrollments = {};
      _cards = {};
    });
    await Future.wait([_loadListings(), _loadCampaigns()]);
    if (!mounted) return;
    setState(() => _loading = false);
    unawaited(_loadEnrollments());
    unawaited(_loadCards());
  }

  // Each list appears on its own, so one failure does not hide the other.
  Future<void> _loadListings() async {
    try {
      final listings = await widget.listings?.listUpcoming(DateTime.now());
      if (!mounted || listings == null) return;
      setState(() => _listings = listings);
      _hidePast();
    } catch (_) {
      if (mounted) setState(() => _listingsFailed = true);
    }
  }

  Future<void> _loadCampaigns() async {
    try {
      final campaigns = await widget.campaigns?.listUpcoming(DateTime.now());
      if (!mounted || campaigns == null) return;
      setState(() => _campaigns = campaigns);
      _hidePast();
    } catch (_) {
      if (mounted) setState(() => _campaignsFailed = true);
    }
  }

  /// Volunteer counts are extra: a card without one still opens.
  Future<void> _loadEnrollments() async {
    final repository = widget.enrollments;
    final listings = _listings;
    if (repository == null || listings.isEmpty) return;
    final found = <String, WorkPartyEnrollment>{};
    await Future.wait([
      for (final listing in listings)
        () async {
          try {
            if (await repository.getEnrollment(listing.id) case final value?) {
              found[listing.id] = value;
            }
          } catch (error) {
            debugPrint('Volunteer count unavailable: ${error.runtimeType}');
          }
        }(),
    ]);
    if (mounted && !_loading) setState(() => _enrollments = found);
  }

  /// Titles and photos are extra as well, and appear as they arrive.
  Future<void> _loadCards() async {
    final repository = PublicCardScope.of(context);
    if (repository == null) return;
    final generation = _generation;
    final ids = [
      for (final listing in _listings) listing.id,
      for (final campaign in _campaigns) campaign.id,
    ];
    await Future.wait([
      for (final id in ids)
        () async {
          try {
            final card = await repository.get(id);
            if (!mounted || card == null || generation != _generation) return;
            setState(() => _cards[id] = card);
          } catch (error) {
            debugPrint('Public card unavailable: ${error.runtimeType}');
          }
        }(),
    ]);
  }

  void _hidePast() {
    if (!mounted) return;
    _expiration?.cancel();
    final now = DateTime.now();
    setState(() {
      _listings = [
        for (final listing in _listings)
          if (listing.scheduledAt.isAfter(now)) listing,
      ];
      _campaigns = [
        for (final campaign in _campaigns)
          if (campaign.deadlineAt.isAfter(now)) campaign,
      ];
    });
    final ends = [
      for (final listing in _listings) listing.scheduledAt,
      for (final campaign in _campaigns) campaign.deadlineAt,
    ]..sort();
    if (ends.isNotEmpty) {
      _expiration = Timer(ends.first.difference(now), _hidePast);
    }
  }

  bool _matches(List<String> texts) {
    final needle = _query.text.trim().toLowerCase();
    return texts.any((text) => text.toLowerCase().contains(needle));
  }

  List<WorkPartyListing> get _shownListings {
    if (_kind == _Kind.fundraising) return const [];
    final shown = [
      for (final listing in _listings)
        if (_matches([
          'Kerja bakti',
          ?_cards[listing.id]?.title,
          listing.area.label,
          listing.schedule,
        ]))
          listing,
    ];
    // An unknown count sorts last rather than looking like the greatest need.
    int room(WorkPartyListing listing) => switch (_enrollments[listing.id]) {
      final value? => value.quota - value.count,
      null => -1,
    };
    if (_order == _Order.neediest) {
      shown.sort((a, b) => room(b).compareTo(room(a)));
    }
    return shown;
  }

  List<FundraisingListing> get _shownCampaigns {
    if (_kind == _Kind.workParty) return const [];
    final shown = [
      for (final campaign in _campaigns)
        if (_matches([
          'Galang dana',
          ?_cards[campaign.id]?.title,
          'Target ${formatRupiah(campaign.targetRupiah)}',
          campaign.deadline,
        ]))
          campaign,
    ];
    int missing(FundraisingListing campaign) =>
        campaign.targetRupiah - (campaign.progress?.totalRupiah ?? 0);
    if (_order == _Order.neediest) {
      shown.sort((a, b) => missing(b).compareTo(missing(a)));
    }
    return shown;
  }

  @override
  Widget build(BuildContext context) {
    final listings = _shownListings;
    final campaigns = _shownCampaigns;
    final total = listings.length + campaigns.length;
    final failed = _listingsFailed || _campaignsFailed;
    final summary = widget.summary;
    return Stack(
      children: [
        RefreshIndicator(
          onRefresh: _refresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: pagePadding(
              context,
              const EdgeInsets.fromLTRB(0, 0, 0, 72),
            ),
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (summary != null)
                      ValueListenableBuilder(
                        valueListenable: summary,
                        builder: (context, value, _) => _SummaryLine(
                          summary: value,
                          onOpen: widget.onOpenActivities,
                        ),
                      ),
                    const SizedBox(height: 12),
                    GuideTarget(
                      'search',
                      child: SearchField(
                        controller: _query,
                        hint: 'Cari kerja bakti atau kampanye',
                        onChanged: () => setState(() {}),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              GuideTarget(
                'filters',
                child: PillRow(
                  children: [
                    for (final kind in _Kind.values)
                      FilterPill(
                        label: kind.label,
                        icon: kind.icon,
                        selected: kind == _kind,
                        onTap: () => setState(() => _kind = kind),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _toolbar(total),
                    if (_loading)
                      const Padding(
                        padding: EdgeInsets.only(bottom: 12),
                        child: LinearProgressIndicator(
                          semanticsLabel: 'Memuat aksi terbuka',
                        ),
                      ),
                    if (_listingsFailed)
                      const NoticeBox(
                        'Daftar aksi terbuka tidak dapat dimuat.',
                        icon: Icons.cloud_off_outlined,
                      ),
                    if (_campaignsFailed)
                      const NoticeBox(
                        'Daftar kampanye tidak dapat dimuat.',
                        icon: Icons.cloud_off_outlined,
                      ),
                    if (total == 0 && !_loading && !failed)
                      _query.text.trim().isEmpty && _kind == _Kind.all
                          ? const EmptyState(
                              icon: Icons.groups_outlined,
                              title: 'Belum ada aksi terbuka',
                              text:
                                  'Kerja bakti dan galang dana yang dibagikan '
                                  'warga muncul di sini.',
                            )
                          : const EmptyState(
                              icon: Icons.search,
                              title: 'Tidak ada hasil',
                              text: 'Coba kata kunci lain atau ubah saringan.',
                            ),
                    for (final (index, listing) in listings.indexed)
                      GuideTarget(
                        index == 0 ? 'event-card' : null,
                        key: ValueKey(listing.id),
                        child: _card(listing),
                      ),
                    if (campaigns.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Semantics(
                        header: true,
                        child: Text(
                          'Galang dana terbuka',
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(fontSize: 17),
                        ),
                      ),
                      const SizedBox(height: 8),
                      for (final campaign in campaigns)
                        _CampaignRow(
                          key: ValueKey(campaign.id),
                          campaign: campaign,
                          card: _cards[campaign.id],
                          onTap: () => widget.onOpenCampaign(campaign.id),
                        ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        if (widget.onOpenMap case final open?)
          Positioned(
            left: 0,
            right: 0,
            bottom: MediaQuery.paddingOf(context).bottom + 6,
            child: Center(
              child: GuideTarget('map-btn', child: _MapButton(onPressed: open)),
            ),
          ),
      ],
    );
  }

  Widget _card(WorkPartyListing listing) {
    Widget card(bool joined) => WorkPartyCard(
      listing: listing,
      enrollment: _enrollments[listing.id],
      card: _cards[listing.id],
      joined: joined,
      onTap: () => widget.onOpenListing(listing.id),
    );
    final summary = widget.summary;
    if (summary == null) return card(false);
    return ValueListenableBuilder(
      valueListenable: summary,
      builder: (context, value, _) =>
          card(value?.joinedIds.contains(listing.id) ?? false),
    );
  }

  Widget _toolbar(int total) => Wrap(
    alignment: WrapAlignment.spaceBetween,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              '$total aksi terbuka',
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
            ),
          ),
          IconButton(
            tooltip: 'Segarkan',
            onPressed: _loading ? null : _refresh,
            icon: const Icon(Icons.refresh, size: 20),
          ),
        ],
      ),
      SortMenu<_Order>(
        value: _order,
        values: _Order.values,
        label: (order) => order.label,
        onChanged: (order) => setState(() => _order = order),
      ),
    ],
  );
}

class _SummaryLine extends StatelessWidget {
  const _SummaryLine({required this.summary, required this.onOpen});

  final AccountSummary? summary;
  final ValueChanged<ActivityView>? onOpen;

  @override
  Widget build(BuildContext context) {
    final palette = ReresikPalette.of(context);
    final muted = TextStyle(color: palette.mutedText, fontSize: 13.5);
    String plain(Tally tally) => '${tally.value}${tally.more ? '+' : ''}';
    final parts = [
      if (summary?.reports case final value?)
        (ActivityView.reports, plain(value), 'laporan'),
      if (summary?.joined case final value?)
        (ActivityView.joined, plain(value), 'aksi'),
      if (summary?.donatedRupiah case final value?)
        (
          ActivityView.donations,
          '${formatRupiahShort(value.value)}${value.more ? '+' : ''}',
          'donasi',
        ),
    ];
    // Keeps its height while loading, so the page does not jump.
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 32),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          for (final (index, (view, value, label)) in parts.indexed) ...[
            if (index > 0) Text(' · ', style: muted),
            Semantics(
              button: true,
              child: InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: onOpen == null ? null : () => onOpen!(view),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Text.rich(
                    TextSpan(
                      text: value,
                      style: TextStyle(
                        color: palette.text,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                      ),
                      children: [TextSpan(text: ' $label', style: muted)],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _CampaignRow extends StatelessWidget {
  const _CampaignRow({
    super.key,
    required this.campaign,
    required this.card,
    required this.onTap,
  });

  final FundraisingListing campaign;
  final PublicCard? card;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = ReresikPalette.of(context);
    final muted = TextStyle(color: palette.mutedText, fontSize: 13);
    final progress = campaign.progress;
    return Card(
      child: Semantics(
        button: true,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (card?.photo case final photo?)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: SizedBox.square(
                      dimension: 84,
                      child: PublicCardPhoto(photo, label: 'Foto lokasi'),
                    ),
                  )
                else
                  const IconTile(Icons.savings_outlined, size: 48),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        card?.title ??
                            'Target ${formatRupiah(campaign.targetRupiah)}',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (card != null)
                        Text(
                          'Target ${formatRupiah(campaign.targetRupiah)}',
                          style: TextStyle(
                            color: palette.mutedText,
                            fontSize: 13,
                          ),
                        ),
                      if (progress != null) ...[
                        const SizedBox(height: 10),
                        ThinProgress(
                          progress.totalRupiah / campaign.targetRupiah,
                        ),
                      ],
                      const SizedBox(height: 6),
                      if (progress == null)
                        Text(
                          'Progres belum tersedia · ${formatTimeLeft(campaign.deadlineAt)}',
                          style: muted,
                        )
                      else
                        CountUp(
                          progress.totalRupiah,
                          format: (total) =>
                              'Tercatat ${formatRupiah(total)} · ${formatTimeLeft(campaign.deadlineAt)}',
                          style: muted,
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MapButton extends StatelessWidget {
  const _MapButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final palette = ReresikPalette.of(context);
    return FilledButton.icon(
      style: FilledButton.styleFrom(
        backgroundColor: palette.card,
        foregroundColor: palette.text,
        elevation: 6,
        shape: StadiumBorder(side: BorderSide(color: palette.cardBorder)),
      ),
      onPressed: onPressed,
      icon: Icon(Icons.map_outlined, size: 20, color: palette.primary),
      label: const Text('Buka peta'),
    );
  }
}
