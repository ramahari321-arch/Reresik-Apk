import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'fundraising_listing.dart';
import 'simulated_donation.dart';
import '../ui/format.dart';
import '../ui/components.dart';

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
        CardTile(
          icon: Icons.savings_outlined,
          title: 'Target ${formatRupiah(listing.targetRupiah)}',
          subtitle: listing.progress == null
              ? 'Batas ${listing.deadline} · Progres sejak fitur ini belum tersedia'
              : 'Tercatat ${formatRupiah(listing.progress!.totalRupiah)} · Batas ${listing.deadline}',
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
    this.donations,
    this.uid,
  });

  final FundraisingListingRepository repository;
  final String id;
  final SimulatedDonationRepository? donations;
  final String? uid;

  @override
  State<FundraisingListingDetail> createState() =>
      _FundraisingListingDetailState();
}

class _FundraisingListingDetailState extends State<FundraisingListingDetail> {
  FundraisingListing? _listing;
  bool _loading = false;
  bool _failed = false;
  SimulatedDonation? _donation;
  bool _donationChecked = false;
  bool _donationBusy = false;
  bool _confirming = false;
  int? _previewAmount;
  String? _donationMessage;
  final _amount = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
    _checkDonation();
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _checkDonation() async {
    final repo = widget.donations;
    final uid = widget.uid;
    if (repo == null || uid == null || _donationBusy) return;
    setState(() {
      _donationBusy = true;
      _donationMessage = null;
    });
    try {
      final result = await repo.get(widget.id, uid);
      if (!mounted) return;
      setState(() {
        _donation = result;
        _donationChecked = true;
        _confirming = false;
      });
    } catch (_) {
      if (mounted) {
        setState(
          () => _donationMessage = 'Status simulasi belum terkonfirmasi.',
        );
      }
    } finally {
      if (mounted) setState(() => _donationBusy = false);
    }
  }

  Future<void> _confirm() async {
    final repo = widget.donations;
    final uid = widget.uid;
    final listing = _listing;
    final amount = _previewAmount;
    if (!_confirming ||
        _donation != null ||
        !_donationChecked ||
        _donationBusy ||
        repo == null ||
        uid == null ||
        listing == null ||
        amount == null ||
        !listing.deadlineAt.isAfter(DateTime.now()) ||
        !validSimulatedDonationAmount(amount, listing.targetRupiah)) {
      setState(() => _donationMessage = 'Nominal atau kampanye tidak valid.');
      return;
    }
    setState(() {
      _donationBusy = true;
      _confirming = false;
      _previewAmount = null;
      _donationMessage = null;
    });
    try {
      final result = await repo.confirm(widget.id, uid, amount);
      if (mounted) {
        setState(() {
          _donation = result;
          _donationMessage =
              'Donasi simulasi tercatat. Tidak ada pembayaran nyata.';
        });
        _load();
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _donationMessage =
              'Hasil belum pasti. Periksa status server sebelum mencoba lagi.',
        );
      }
    } finally {
      if (mounted) setState(() => _donationBusy = false);
    }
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
        Text('Target ${formatRupiah(listing.targetRupiah)}'),
        Text('Batas ${listing.deadline}'),
        if (listing.progress case final progress?) ...[
          Text(
            'Donasi simulasi tercatat sejak fitur progres: ${formatRupiah(progress.totalRupiah)}',
          ),
          Text(
            '${progress.donorCount} akun berpartisipasi sejak fitur progres',
          ),
          LinearProgressIndicator(
            value: progress.displayFractionOf(listing.targetRupiah),
          ),
        ] else
          const Text(
            'Progres sejak fitur ini belum tersedia. Catatan lama belum dihitung.',
          ),
        if (widget.donations != null && widget.uid != null) ...[
          if (_donationBusy) const LinearProgressIndicator(),
          if (_donationMessage != null) Text(_donationMessage!),
          if (_donation != null)
            Text(
              'Simulasi Anda: ${formatRupiah(_donation!.amountRupiah)}. Tidak ada uang berpindah.',
            ),
          if (!_donationChecked && !_donationBusy)
            OutlinedButton(
              onPressed: _checkDonation,
              child: const Text('Periksa status simulasi'),
            ),
          if (_donationChecked &&
              _donation == null &&
              !_donationBusy &&
              listing.deadlineAt.isAfter(DateTime.now())) ...[
            TextField(
              controller: _amount,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText:
                    'Nominal simulasi (Rp1–${formatRupiah(listing.targetRupiah)})',
              ),
            ),
            if (_confirming) ...[
              Text(
                'Konfirmasi donasi simulasi ${formatRupiah(_previewAmount!)}. Tidak ada transfer, pembayaran, atau saldo nyata.',
              ),
              FilledButton(
                onPressed: _confirm,
                child: const Text('Konfirmasi donasi simulasi'),
              ),
              TextButton(
                onPressed: () => setState(() => _confirming = false),
                child: const Text('Batal'),
              ),
            ] else
              OutlinedButton(
                onPressed: () {
                  final amount = int.tryParse(_amount.text.trim());
                  if (amount == null ||
                      !validSimulatedDonationAmount(
                        amount,
                        listing.targetRupiah,
                      )) {
                    setState(
                      () => _donationMessage =
                          'Nominal atau kampanye tidak valid.',
                    );
                    return;
                  }
                  setState(() {
                    _previewAmount = amount;
                    _confirming = true;
                    _donationMessage = null;
                  });
                },
                child: const Text('Lanjut simulasi donasi'),
              ),
          ],
          OutlinedButton(
            onPressed: _donationBusy ? null : _checkDonation,
            child: const Text('Segarkan status donasi'),
          ),
        ],
      ],
      OutlinedButton(
        onPressed: _loading ? null : _load,
        child: const Text('Segarkan ringkasan'),
      ),
    ],
  );
}
