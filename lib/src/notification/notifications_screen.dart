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
        color: Colors.white,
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
    builder: (context, _) => ListView(
      padding: pagePadding(context, const EdgeInsets.fromLTRB(24, 12, 24, 16)),
      children: [
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: TextButton(
            onPressed: center.loading ? null : center.refresh,
            child: const Text('Segarkan'),
          ),
        ),
        if (push case final push?) _PushPrompt(uid: uid, push: push),
        if (center.loading)
          const LinearProgressIndicator(semanticsLabel: 'Memuat notifikasi'),
        if (center.incomplete)
          Semantics(
            liveRegion: true,
            child: const Text(
              'Sebagian notifikasi tidak dapat dimuat. Coba segarkan.',
            ),
          )
        else if (center.items.isEmpty && center.loaded)
          const _Empty(),
        for (final item in center.items)
          _NotificationTile(
            item: item,
            unread: center.isUnread(item),
            onTap: () => onOpen(item.target),
          ),
      ],
    ),
  );
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) {
    final muted = ReresikPalette.of(context).mutedText;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 64),
      child: Column(
        children: [
          Icon(Icons.notifications_none, size: 48, color: muted),
          const SizedBox(height: 12),
          const Text('Belum ada notifikasi.'),
          Text(
            'Kabar laporan, undangan, dan jadwalmu muncul di sini.',
            textAlign: TextAlign.center,
            style: TextStyle(color: muted),
          ),
        ],
      ),
    );
  }
}

class _NotificationTile extends StatelessWidget {
  const _NotificationTile({
    required this.item,
    required this.unread,
    required this.onTap,
  });

  final AppNotification item;
  final bool unread;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = ReresikPalette.of(context);
    final text = unread ? palette.onSoftGreen : null;
    return Card(
      key: ValueKey('notification-${item.id}'),
      color: unread ? palette.softGreen : null,
      child: ListTile(
        isThreeLine: true,
        leading: Icon(item.icon, color: text ?? palette.mutedText),
        title: Text(
          item.title,
          semanticsLabel: unread ? '${item.title}, belum dibaca' : null,
          style: TextStyle(
            color: text,
            fontWeight: unread ? FontWeight.w700 : FontWeight.w600,
          ),
        ),
        subtitle: Text(
          '${item.body}\n${formatDateTime(item.time.toLocal())}',
          style: TextStyle(color: text ?? palette.mutedText),
        ),
        onTap: onTap,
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
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Dapatkan kabar di HP walau Reresik sedang ditutup.'),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: _busy ? null : _enable,
              child: const Text('Nyalakan notifikasi'),
            ),
            if (_refused)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Semantics(
                  liveRegion: true,
                  child: const Text(
                    'Belum diizinkan. Buka Setelan HP > Aplikasi > Reresik > Notifikasi.',
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
