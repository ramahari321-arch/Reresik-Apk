import 'package:material_ui/material_ui.dart';

import '../ui/format.dart';
import '../ui/theme.dart';
import '../ui/components.dart';
import 'app_notification.dart';
import 'notification_center.dart';
import 'push_service.dart';

/// Bell for the Beranda header, with a dot while something is unread.
class NotificationBell extends StatelessWidget {
  const NotificationBell({
    super.key,
    required this.center,
    required this.onPressed,
  });

  final NotificationCenter center;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: center,
    builder: (context, _) {
      final unread = center.unread;
      return IconButton(
        tooltip: unread == 0 ? 'Notifikasi' : 'Notifikasi, $unread baru',
        onPressed: onPressed,
        icon: Badge(
          isLabelVisible: unread > 0,
          smallSize: 10,
          child: const Icon(Icons.notifications_outlined),
        ),
      );
    },
  );
}

class NotificationsScreen extends StatelessWidget {
  const NotificationsScreen({
    super.key,
    required this.uid,
    required this.center,
    required this.push,
    required this.onOpen,
  });

  final String uid;
  final NotificationCenter center;
  final PushService? push;
  final ValueChanged<NotificationTarget> onOpen;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: center,
    builder: (context, _) {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      bool isToday(AppNotification item) =>
          !item.time.toLocal().isBefore(today);
      return RefreshIndicator(
        onRefresh: center.refresh,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: pagePadding(context, const EdgeInsets.fromLTRB(0, 4, 0, 16)),
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (push case final push?) _PushPrompt(uid: uid, push: push),
                  if (center.loading)
                    const LinearProgressIndicator(
                      semanticsLabel: 'Memuat notifikasi',
                    ),
                  if (center.incomplete)
                    NoticeBox(
                      'Sebagian notifikasi tidak dapat dimuat.',
                      icon: Icons.cloud_off_outlined,
                      action: TextButton(
                        onPressed: center.loading ? null : center.refresh,
                        child: const Text('Coba lagi'),
                      ),
                    )
                  else if (center.items.isEmpty && center.loaded)
                    const EmptyState(
                      icon: Icons.notifications_outlined,
                      title: 'Belum ada notifikasi',
                      text: 'Kabar laporan, undangan, dan jadwalmu muncul di sini.',
                    ),
                ],
              ),
            ),
            for (final (label, items) in [
              ('Hari ini', center.items.where(isToday)),
              ('Sebelumnya', center.items.where((item) => !isToday(item))),
            ])
              if (items.isNotEmpty) ...[
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: SectionLabel(label),
                ),
                for (final item in items)
                  _NotificationTile(
                    item: item,
                    unread: center.isUnread(item),
                    onTap: () => onOpen(item.target),
                  ),
              ],
          ],
        ),
      );
    },
  );
}

class _NotificationTile extends StatelessWidget {
  _NotificationTile({
    required this.item,
    required this.unread,
    required this.onTap,
  }) : super(key: ValueKey('notification-${item.id}'));

  final AppNotification item;
  final bool unread;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = ReresikPalette.of(context);
    final (background, foreground) = switch (item.tone) {
      NotificationTone.good => (palette.softGreen, palette.onSoftGreen),
      NotificationTone.bad => (palette.softRed, palette.onSoftRed),
      NotificationTone.soon => (palette.softYellow, palette.onSoftYellow),
    };
    return Material(
      color: unread
          ? palette.softGreen.withValues(alpha: .45)
          : Colors.transparent,
      child: Semantics(
        button: true,
        child: InkWell(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: palette.cardBorder)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                IconTile(
                  item.icon,
                  background: background,
                  foreground: foreground,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.title,
                        semanticsLabel: unread
                            ? '${item.title}, belum dibaca'
                            : null,
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: unread
                              ? FontWeight.w600
                              : FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        item.body,
                        style: TextStyle(
                          color: palette.mutedText,
                          fontSize: 13.5,
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        formatRelative(item.time, now: DateTime.now()),
                        style: TextStyle(
                          color: palette.mutedText,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                if (unread)
                  Container(
                    width: 8,
                    height: 8,
                    margin: const EdgeInsets.only(top: 6, left: 8),
                    decoration: BoxDecoration(
                      color: palette.primary,
                      shape: BoxShape.circle,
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

/// Offers phone notifications until Android allows them.
class _PushPrompt extends StatefulWidget {
  const _PushPrompt({required this.uid, required this.push});

  final String uid;
  final PushService push;

  @override
  State<_PushPrompt> createState() => _PushPromptState();
}

class _PushPromptState extends State<_PushPrompt> {
  bool _show = false;
  bool _refused = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    try {
      final allowed = await widget.push.isAllowed();
      if (mounted) setState(() => _show = !allowed);
    } catch (_) {
      // Without an answer there is nothing useful to offer.
    }
  }

  Future<void> _enable() async {
    setState(() => _busy = true);
    var allowed = false;
    try {
      allowed = await widget.push.requestPermission();
      if (allowed) await widget.push.register(widget.uid);
    } catch (_) {
      // Shown below as refused, with the way to change it.
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _show = !allowed;
      _refused = !allowed;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!_show) return const SizedBox.shrink();
    return NoticeBox(
      _refused
          ? 'Belum diizinkan. Buka Setelan HP > Aplikasi > Reresik > Notifikasi.'
          : 'Notifikasi push nonaktif. Kabar baru hanya tampil di sini.',
      icon: Icons.notifications_off_outlined,
      action: TextButton(
        style: TextButton.styleFrom(
          backgroundColor: ReresikPalette.of(context).softGreen,
          foregroundColor: ReresikPalette.of(context).onSoftGreen,
        ),
        onPressed: _busy ? null : _enable,
        child: const Text('Aktifkan'),
      ),
    );
  }
}
