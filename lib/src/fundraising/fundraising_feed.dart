import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'fundraising_listing.dart';

class FundraisingFeed extends StatefulWidget {
  const FundraisingFeed({
    super.key,
    required this.repository,
    required this.onOpen,
  });

  final FundraisingListingRepository repository;
  final ValueChanged<String> onOpen;

  @override
  State<FundraisingFeed> createState() => _FundraisingFeedState();
}

class _FundraisingFeedState extends State<FundraisingFeed> {
  List<FundraisingListing> _listings = [];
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
    if (_loading) return;
    final repository = widget.repository;
    _expiration?.cancel();
    setState(() {
      _loading = true;
      _failed = false;
      _listings = [];
    });
    try {
      final listings = await repository.listUpcoming(DateTime.now());
      if (!mounted || widget.repository != repository) return;
      setState(() => _listings = listings);
      _hidePast();
    } catch (_) {
      if (mounted && widget.repository == repository) {
        setState(() => _failed = true);
      }
    } finally {
      if (mounted && widget.repository == repository) {
        setState(() => _loading = false);
      }
    }
  }

  void _hidePast() {
    if (!mounted) return;
    final now = DateTime.now();
    setState(
      () => _listings = [
        for (final listing in _listings)
          if (listing.deadlineAt.isAfter(now)) listing,
      ],
    );
    if (_listings.isNotEmpty) {
      _expiration = Timer(
        _listings.first.deadlineAt.difference(now),
        _hidePast,
      );
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        'Galang dana terbuka',
        style: Theme.of(context).textTheme.titleLarge,
      ),
      const SizedBox(height: 8),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: OutlinedButton(
          onPressed: _loading ? null : _refresh,
          child: const Text('Segarkan kampanye'),
        ),
      ),
      if (_loading)
        const LinearProgressIndicator(semanticsLabel: 'Memuat kampanye')
      else if (_failed)
        const Text('Daftar kampanye tidak dapat dimuat.')
      else if (_listings.isEmpty)
        const Text('Belum ada kampanye aktif.'),
      for (final listing in _listings)
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text('Target Rp${listing.targetRupiah}'),
          subtitle: Text('Batas ${listing.deadline}'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => widget.onOpen(listing.id),
        ),
    ],
  );
}

class FundraisingListingDetail extends StatefulWidget {
  const FundraisingListingDetail({
    super.key,
    required this.repository,
    required this.id,
  });

  final FundraisingListingRepository repository;
  final String id;

  @override
  State<FundraisingListingDetail> createState() =>
      _FundraisingListingDetailState();
}

class _FundraisingListingDetailState extends State<FundraisingListingDetail> {
  FundraisingListing? _listing;
  bool _loading = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (_loading) return;
    final repository = widget.repository;
    final id = widget.id;
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final listing = await repository.get(id);
      if (!mounted || widget.repository != repository || widget.id != id) {
        return;
      }
      setState(() => _listing = listing);
    } catch (_) {
      if (mounted && widget.repository == repository && widget.id == id) {
        setState(() => _failed = true);
      }
    } finally {
      if (mounted && widget.repository == repository && widget.id == id) {
        setState(() => _loading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(24),
    children: [
      Text(
        'Ringkasan galang dana',
        style: Theme.of(context).textTheme.titleLarge,
      ),
      const Text('Simulasi; belum ada donasi atau pembayaran.'),
      if (_loading) const LinearProgressIndicator(),
      if (_failed) const Text('Ringkasan belum dapat dimuat.'),
      if (!_loading && !_failed && _listing == null)
        const Text('Kampanye tidak ditemukan.'),
      if (_listing case final listing?) ...[
        Text('Target Rp${listing.targetRupiah}'),
        Text('Batas ${listing.deadline}'),
      ],
      OutlinedButton(
        onPressed: _loading ? null : _load,
        child: const Text('Segarkan ringkasan'),
      ),
    ],
  );
}
