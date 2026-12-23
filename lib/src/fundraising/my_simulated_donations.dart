import 'package:material_ui/material_ui.dart';

import 'simulated_donation_history.dart';
import '../ui/format.dart';
import '../ui/components.dart';
import '../ui/theme.dart';
import '../sharing/public_card.dart';
import '../ui/count_up.dart';

class MySimulatedDonations extends StatefulWidget {
  const MySimulatedDonations({
    super.key,
    required this.uid,
    required this.repository,
    required this.onOpen,
    this.refresh,
  });

  final String uid;
  final SimulatedDonationHistoryRepository repository;
  final ValueChanged<String> onOpen;

  /// Reloads from the first page, like pulling the list down.
  final Listenable? refresh;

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
    widget.refresh?.addListener(_load);
    _load();
  }

  @override
  void didUpdateWidget(MySimulatedDonations oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refresh != widget.refresh) {
      oldWidget.refresh?.removeListener(_load);
      widget.refresh?.addListener(_load);
    }
  }

  @override
  void dispose() {
    widget.refresh?.removeListener(_load);
    super.dispose();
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
  Widget build(BuildContext context) {
    final next = _next;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_loading)
          const LinearProgressIndicator(
            semanticsLabel: 'Memuat riwayat donasi',
          ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _load,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: pagePadding(
                context,
                const EdgeInsets.fromLTRB(20, 16, 20, 16),
              ),
              children: [
                if (_items.isNotEmpty) _total(context),
                const NoticeBox(
                  'Simulasi saja; tidak ada uang berpindah. Catatan sebelum '
                  'fitur riwayat ini ada tetap terlihat di detail kampanye.',
                  icon: Icons.info_outline,
                ),
                if (_failed)
                  const NoticeBox(
                    'Riwayat belum dapat dimuat.',
                    icon: Icons.cloud_off_outlined,
                  ),
                if (!_loading && !_failed && _items.isEmpty)
                  const EmptyState(
                    icon: Icons.savings_outlined,
                    title: 'Belum ada donasi',
                    text: 'Donasi simulasi yang kamu catat muncul di sini.',
                  ),
                if (_items.isNotEmpty) ...[
                  const SectionLabel('Riwayat'),
                  Card(
                    child: Column(
                      children: [
                        for (final (index, item) in _items.indexed) ...[
                          if (index > 0)
                            Divider(
                              height: 1,
                              color: ReresikPalette.of(context).cardBorder,
                            ),
                          ListTile(
                            leading: const IconTile(Icons.savings_outlined),
                            title: PublicCardBuilder(
                              listingId: item.listingId,
                              builder: (context, card) => Text(
                                card?.title ?? 'Donasi simulasi',
                                style: const TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                            subtitle: Text(
                              formatDateTime(item.createdAt.toLocal()),
                              style: TextStyle(
                                color: ReresikPalette.of(context).mutedText,
                                fontSize: 12.5,
                              ),
                            ),
                            trailing: Text(
                              formatRupiah(item.amountRupiah),
                              style: TextStyle(
                                color: ReresikPalette.of(context).primary,
                                fontSize: 14.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            onTap: () => widget.onOpen(item.listingId),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
                if (next != null)
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: OutlinedButton(
                      onPressed: _loading ? null : () => _load(after: next),
                      child: const Text('Muat riwayat berikutnya'),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _total(BuildContext context) {
    final palette = ReresikPalette.of(context);
    final muted = TextStyle(color: palette.mutedText, fontSize: 12.5);
    final total = _items.fold(0, (sum, item) => sum + item.amountRupiah);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            const IconTile(Icons.savings_outlined, size: 44),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _next == null
                        ? 'Total donasi simulasi'
                        : 'Total dari yang sudah dimuat',
                    style: muted,
                  ),
                  CountUp(
                    total,
                    format: formatRupiah,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            Text('${_items.length} catatan', style: muted),
          ],
        ),
      ),
    );
  }
}
