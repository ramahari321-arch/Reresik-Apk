import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'fundraising_listing.dart';
import 'simulated_donation.dart';
import '../ui/format.dart';
import '../ui/components.dart';
import '../ui/theme.dart';
import '../sharing/public_card.dart';
import '../ui/count_up.dart';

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

  /// Amount to float over the total once it includes this donation.
  int? _added;
  DateTime? _loadedAt;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _refreshIfStale);
    _load();
    _checkDonation();
  }

  /// Others may have donated while the app was in the background.
  void _refreshIfStale() {
    final last = _loadedAt;
    if (last == null ||
        DateTime.now().difference(last) >= const Duration(seconds: 30)) {
      _load();
    }
  }

  @override
  void dispose() {
    _lifecycle.dispose();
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
        await _load();
        // Only once the new total is on screen.
        if (mounted && !_failed) setState(() => _added = amount);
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
    _loadedAt = DateTime.now();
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

  static const _quickAmounts = [10000, 25000, 50000, 100000];

  @override
  Widget build(BuildContext context) {
    final listing = _listing;
    return ListView(
      padding: pagePadding(context),
      children: [
        PublicCardBuilder(
          listingId: widget.id,
          builder: (context, card) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (card?.photo case final photo?) ...[
                PublicCardHero(photo),
                const SizedBox(height: 16),
              ],
              const Pill('Galang dana'),
              const SizedBox(height: 10),
              Text(
                card?.title ?? 'Ringkasan galang dana',
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (_loading)
          const LinearProgressIndicator(semanticsLabel: 'Memuat kampanye'),
        if (_failed)
          const NoticeBox(
            'Ringkasan belum dapat dimuat.',
            icon: Icons.cloud_off_outlined,
          ),
        if (!_loading && !_failed && listing == null)
          const NoticeBox('Kampanye tidak ditemukan.'),
        if (listing != null) ...[
          // Keyed, so the loading bar above cannot restart its animation.
          KeyedSubtree(
            key: const ValueKey('campaign-progress'),
            child: _buildProgress(listing),
          ),
          NoticeBox(
            'Simulasi; belum ada donasi atau pembayaran. Batas ${listing.deadline}.',
          ),
          if (widget.donations != null && widget.uid != null)
            KeyedSubtree(
              key: const ValueKey('campaign-donation'),
              child: _buildDonation(listing),
            ),
        ],
        TextButton(
          onPressed: _loading ? null : _load,
          child: const Text('Segarkan ringkasan'),
        ),
      ],
    );
  }

  Widget _buildProgress(FundraisingListing listing) {
    final palette = ReresikPalette.of(context);
    final muted = TextStyle(color: palette.mutedText, fontSize: 13);
    final progress = listing.progress;
    Widget stat(String value, String label) => Expanded(
      child: MergeSemantics(
        child: Column(
          children: [
            Text(
              value,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            Text(
              label,
              textAlign: TextAlign.center,
              style: muted.copyWith(fontSize: 12),
            ),
          ],
        ),
      ),
    );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (progress != null) ...[
              Text('Tercatat (simulasi)', style: muted),
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 10,
                children: [
                  CountUp(
                    progress.totalRupiah,
                    format: formatRupiah,
                    style: const TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -.5,
                    ),
                  ),
                  if (_added case final added?)
                    AddedAmount(
                      '+${formatRupiah(added)}',
                      style: TextStyle(
                        color: palette.primary,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                ],
              ),
            ],
            Text(
              'Target ${formatRupiah(listing.targetRupiah)}',
              style: progress == null
                  ? const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)
                  : muted,
            ),
            const SizedBox(height: 12),
            if (progress == null)
              Text(
                'Progres sejak fitur ini belum tersedia. Catatan lama belum dihitung.',
                style: muted,
              )
            else ...[
              ThinProgress(progress.displayFractionOf(listing.targetRupiah)),
              const SizedBox(height: 16),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  stat(
                    '${progress.totalRupiah * 100 ~/ listing.targetRupiah}%',
                    'tercapai',
                  ),
                  stat('${progress.donorCount}', 'donatur'),
                  stat(formatTimeLeft(listing.deadlineAt), 'batas waktu'),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                'Dihitung sejak fitur progres tersedia.',
                style: muted.copyWith(fontSize: 12),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildDonation(FundraisingListing listing) => SectionCard(
    icon: Icons.volunteer_activism_outlined,
    title: 'Donasi simulasi',
    children: [
      if (_donationBusy)
        const LinearProgressIndicator(semanticsLabel: 'Memeriksa donasi'),
      if (_donationMessage case final message?)
        NoticeBox(message, margin: EdgeInsets.zero),
      if (_donation case final donation?)
        NoticeBox(
          'Simulasi Anda: ${formatRupiah(donation.amountRupiah)}. Tidak ada uang berpindah.',
          tone: NoticeTone.success,
          margin: EdgeInsets.zero,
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
          enabled: !_confirming,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            labelText:
                'Nominal simulasi (Rp1–${formatRupiah(listing.targetRupiah)})',
          ),
        ),
        if (_confirming) ...[
          NoticeBox(
            'Konfirmasi donasi simulasi ${formatRupiah(_previewAmount!)}. Tidak ada transfer, pembayaran, atau saldo nyata.',
            margin: EdgeInsets.zero,
          ),
          FilledButton(
            onPressed: _confirm,
            child: const Text('Konfirmasi donasi simulasi'),
          ),
          TextButton(
            onPressed: () => setState(() => _confirming = false),
            child: const Text('Batal'),
          ),
        ] else ...[
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final amount in _quickAmounts)
                if (amount <= listing.targetRupiah)
                  FilterPill(
                    label: formatRupiahShort(amount),
                    selected: _amount.text == '$amount',
                    onTap: () => setState(() => _amount.text = '$amount'),
                  ),
            ],
          ),
          FilledButton(
            onPressed: () => _preview(listing),
            child: const Text('Lanjut simulasi donasi'),
          ),
        ],
      ],
      TextButton(
        onPressed: _donationBusy ? null : _checkDonation,
        child: const Text('Segarkan status donasi'),
      ),
    ],
  );

  void _preview(FundraisingListing listing) {
    final amount = int.tryParse(_amount.text.trim());
    final valid =
        amount != null &&
        validSimulatedDonationAmount(amount, listing.targetRupiah);
    setState(() {
      _previewAmount = valid ? amount : null;
      _confirming = valid;
      _donationMessage = valid ? null : 'Nominal atau kampanye tidak valid.';
    });
  }
}
