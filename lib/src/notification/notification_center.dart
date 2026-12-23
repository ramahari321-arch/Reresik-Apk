import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_notification.dart';
import 'push_service.dart';

/// Notification list and read state for one signed-in account.
class NotificationCenter extends ChangeNotifier {
  NotificationCenter(this._uid, this._feed, this._push);

  final String _uid;
  final NotificationFeed _feed;
  final PushService? _push;

  List<AppNotification> items = const [];
  bool loading = false;
  bool incomplete = false;
  bool loaded = false;
  Set<String> _seen = const {};
  bool _seenLoaded = false;
  bool _again = false;
  bool _disposed = false;
  DateTime? _refreshedAt;

  String get _storageKey => 'notifications_seen_$_uid';

  bool isUnread(AppNotification item) =>
      _seenLoaded && !_seen.contains(item.id);

  int get unread => items.where(isUnread).length;

  Future<void> refresh() async {
    if (loading) {
      _again = true; // A push arrived mid-load; the result may predate it.
      return;
    }
    loading = true;
    notifyListeners();
    do {
      _again = false;
      _refreshedAt = DateTime.now();
      if (!_seenLoaded) await _loadSeen();
      final page = await _feed.load(_uid);
      if (_disposed) return;
      // Keep what is on screen when a source failed.
      items = page.incomplete
          ? ({
              for (final item in [...items, ...page.items]) item.id: item,
            }.values.toList()..sort((a, b) => b.time.compareTo(a.time)))
          : page.items;
      incomplete = page.incomplete;
      if (page.reminders case final reminders?) {
        unawaited(_push?.scheduleReminders(_uid, reminders));
      }
    } while (_again);
    loading = false;
    loaded = true;
    notifyListeners();
  }

  /// For returning to the app: skips the reads when the list is still recent.
  Future<void> refreshIfStale() async {
    final last = _refreshedAt;
    if (last == null ||
        DateTime.now().difference(last) >= const Duration(minutes: 1)) {
      await refresh();
    }
  }

  Future<void> _loadSeen() async {
    try {
      final stored = (await SharedPreferences.getInstance()).getStringList(
        _storageKey,
      );
      _seen = {..._seen, ...?stored};
    } catch (error) {
      debugPrint('Read state unavailable: ${error.runtimeType}');
    }
    _seenLoaded = true;
  }

  Future<void> markAllSeen() async {
    if (unread == 0) return;
    // Anything no longer listed can be forgotten, unless a source is missing.
    _seen = {if (incomplete) ..._seen, for (final item in items) item.id};
    notifyListeners();
    try {
      await (await SharedPreferences.getInstance()).setStringList(
        _storageKey,
        _seen.toList(),
      );
    } catch (error) {
      debugPrint('Read state not saved: ${error.runtimeType}');
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
