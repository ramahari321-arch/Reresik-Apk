import 'package:material_ui/material_ui.dart';

import 'simulated_donation_history.dart';
import '../ui/format.dart';
import '../ui/components.dart';

class MySimulatedDonations extends StatefulWidget {
  const MySimulatedDonations({
    super.key,
    required this.uid,
    required this.repository,
    required this.onBack,
    required this.onOpen,
  });

  final String uid;
  final SimulatedDonationHistoryRepository repository;
  final VoidCallback onBack;
  final ValueChanged<String> onOpen;

  @override
  State<MySimulatedDonations> createState() => _MySimulatedDonationsState();
}

class _MySimulatedDonationsState extends State<MySimulatedDonations> {
  List<SimulatedDonationHistoryItem> _items = [];
  SimulatedDonationHistoryCursor? _next;
  bool _loading = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({SimulatedDonationHistoryCursor? after}) async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final page = await widget.repository.list(widget.uid, after: after);
      if (!mounted) return;
      setState(() {
        _items = after == null ? page.items : [..._items, ...page.items];
        _next = page.next;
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
      Text('Donasi Saya', style: Theme.of(context).textTheme.titleLarge),
      const Text(
        'Simulasi saja; tidak ada uang berpindah. Riwayat menampilkan catatan baru sejak fitur ini tersedia. Catatan lama tetap dapat dilihat pada detail kampanye.',
      ),
      TextButton(
        onPressed: widget.onBack,
        child: const Text('Kembali ke laporan saya'),
      ),
      OutlinedButton(
        onPressed: _loading ? null : () => _load(),
        child: const Text('Segarkan riwayat'),
      ),
      if (_loading) const LinearProgressIndicator(),
      if (_failed) const Text('Riwayat belum dapat dimuat.'),
      if (!_loading && !_failed && _items.isEmpty)
        const Text('Belum ada catatan simulasi baru.'),
      for (final item in _items)
        CardTile(
          icon: Icons.savings_outlined,
          title: 'Simulasi ${formatRupiah(item.amountRupiah)}',
          subtitle:
              'Kampanye ${item.listingId} · ${formatDateTime(item.createdAt.toLocal())}',
          onTap: () => widget.onOpen(item.listingId),
        ),
      if (_next != null && !_loading)
        OutlinedButton(
          onPressed: () => _load(after: _next),
          child: const Text('Muat riwayat berikutnya'),
        ),
    ],
  );
}
