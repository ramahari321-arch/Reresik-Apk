import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'work_party_listing.dart';

class WorkPartyFeed extends StatefulWidget {
  const WorkPartyFeed({
    super.key,
    required this.repository,
    required this.onOpen,
  });

  final WorkPartyListingRepository repository;
  final ValueChanged<String> onOpen;

  @override
  State<WorkPartyFeed> createState() => _WorkPartyFeedState();
}

class _WorkPartyFeedState extends State<WorkPartyFeed> {
  List<WorkPartyListing> _listings = [];
  Timer? _expiration;
  bool _loading = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void dispose() {
    _expiration?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    if (!mounted || _loading) return;
    _expiration?.cancel();
    setState(() {
      _loading = true;
      _failed = false;
      _listings = [];
    });
    try {
      final listings = await widget.repository.listUpcoming(DateTime.now());
      if (!mounted) return;
      setState(() => _listings = listings);
      _hidePast();
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _hidePast() {
    if (!mounted) return;
    final now = DateTime.now();
    setState(
      () => _listings = [
        for (final listing in _listings)
          if (listing.scheduledAt.isAfter(now)) listing,
      ],
    );
    if (_listings.isNotEmpty) {
      // Repository sorts by ascending schedule.
      _expiration = Timer(
        _listings.first.scheduledAt.difference(now),
        _hidePast,
      );
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        'Kerja bakti terbuka',
        style: Theme.of(context).textTheme.titleLarge,
      ),
      const SizedBox(height: 8),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: OutlinedButton(
          onPressed: _loading ? null : _refresh,
          child: const Text('Segarkan aksi'),
        ),
      ),
      if (_loading)
        const LinearProgressIndicator(semanticsLabel: 'Memuat aksi terbuka')
      else if (_failed)
        const Text('Daftar aksi terbuka tidak dapat dimuat.')
      else if (_listings.isEmpty)
        const Text('Belum ada kerja bakti terbuka yang akan datang.'),
      for (final listing in _listings)
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(listing.area.label),
          subtitle: Text(listing.schedule),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => widget.onOpen(listing.id),
        ),
    ],
  );
}

class WorkPartyListingDetail extends StatefulWidget {
  const WorkPartyListingDetail({
    super.key,
    required this.repository,
    required this.id,
  });

  final WorkPartyListingRepository? repository;
  final String id;

  @override
  State<WorkPartyListingDetail> createState() => _WorkPartyListingDetailState();
}

class _WorkPartyListingDetailState extends State<WorkPartyListingDetail> {
  WorkPartyListing? _listing;
  Timer? _expiration;
  bool _loading = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void dispose() {
    _expiration?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    if (!mounted || _loading) return;
    _expiration?.cancel();
    setState(() {
      _listing = null;
      _loading = true;
      _failed = false;
    });
    try {
      final repository = widget.repository;
      if (repository == null) throw StateError('Layanan aksi tidak tersedia.');
      final listing = await repository.get(widget.id);
      if (!mounted || listing == null) return;
      final remaining = listing.scheduledAt.difference(DateTime.now());
      if (remaining <= Duration.zero) return;
      setState(() => _listing = listing);
      _expiration = Timer(remaining, () {
        if (mounted) setState(() => _listing = null);
      });
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(24),
    children: [
      if (_loading)
        const LinearProgressIndicator(semanticsLabel: 'Memuat aksi terbuka')
      else ...[
        if (_listing case final listing?) ...[
          Text(
            listing.area.label,
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          Text(listing.schedule),
        ] else
          Semantics(
            liveRegion: true,
            child: Text(
              _failed
                  ? 'Aksi terbuka tidak dapat dimuat.'
                  : 'Aksi terbuka tidak tersedia.',
            ),
          ),
      ],
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: OutlinedButton(
          onPressed: _loading ? null : _refresh,
          child: const Text('Segarkan aksi'),
        ),
      ),
    ],
  );
}
