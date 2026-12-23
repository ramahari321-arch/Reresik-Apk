import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;

import 'app_notification.dart';
import 'push_service.dart';

const _updates = AndroidNotificationChannel(
  'reresik_updates', // The gateway sends to this ID.
  'Kabar laporan dan undangan',
  importance: Importance.high,
);
const _reminders = AndroidNotificationChannel(
  'reresik_reminders',
  'Pengingat kerja bakti',
  importance: Importance.high,
);

class _Signal extends ChangeNotifier {
  void fire() => notifyListeners();
}

/// Android notifications: FCM for events, local alarms for reminders.
class DevicePushService implements PushService {
  DevicePushService._(this._firestore, this._messaging);

  static const _fidKey = 'push_installation_id';
  static const _offKey = 'push_off';

  /// Null when the platform has no support or setup fails; the in-app list
  /// keeps working either way.
  static Future<PushService?> start(
    FirebaseFirestore firestore,
    FirebaseMessaging Function() messaging,
  ) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return null;
    try {
      final service = DevicePushService._(firestore, messaging());
      await service._initialize();
      return service;
    } catch (error) {
      debugPrint('Push unavailable: ${error.runtimeType}');
      return null;
    }
  }

  final FirebaseFirestore _firestore;
  final FirebaseMessaging _messaging;
  final _local = FlutterLocalNotificationsPlugin();
  final _received = _Signal();
  String? _uid;

  @override
  Listenable get received => _received;

  @override
  final tapped = ValueNotifier<PushTap?>(null);

  Future<void> _initialize() async {
    await _local.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('ic_notification'),
      ),
      onDidReceiveNotificationResponse: (response) =>
          _tapPayload(response.payload),
    );
    final android = _local
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    await android?.createNotificationChannel(_updates);
    await android?.createNotificationChannel(_reminders);

    FirebaseMessaging.onMessage.listen(_showForeground);
    FirebaseMessaging.onMessageOpenedApp.listen(_tapMessage);
    _messaging.onRegistered.listen(
      (fid) => unawaited(_quietly(() => _registered(fid))),
    );
    final launch = await _local.getNotificationAppLaunchDetails();
    if (launch?.didNotificationLaunchApp ?? false) {
      _tapPayload(launch!.notificationResponse?.payload);
    }
    if (await _messaging.getInitialMessage() case final message?) {
      _tapMessage(message);
    }
  }

  void _tapMessage(RemoteMessage message) =>
      _tap(message.data['uid'], message.data['target']);

  void _tapPayload(String? payload) {
    final split = payload?.indexOf('|') ?? -1;
    if (split > 0) {
      _tap(payload!.substring(0, split), payload.substring(split + 1));
    }
  }

  void _tap(Object? uid, Object? target) {
    final decoded = NotificationTarget.decode(target);
    if (uid is String && decoded != null) {
      tapped.value = (uid: uid, target: decoded);
    }
  }

  /// Android shows a push by itself only while the app is in the background.
  Future<void> _showForeground(RemoteMessage message) async {
    final notification = message.notification;
    if (notification == null || message.data['uid'] != _uid) return;
    _received.fire();
    await _quietly(
      () => _local.show(
        id:
            (notification.android?.tag ?? message.messageId).hashCode &
            0x7fffffff,
        title: notification.title,
        body: notification.body,
        notificationDetails: _details(_updates),
        payload: '$_uid|${message.data['target']}',
      ),
    );
  }

  static NotificationDetails _details(AndroidNotificationChannel channel) =>
      NotificationDetails(
        android: AndroidNotificationDetails(
          channel.id,
          channel.name,
          importance: Importance.high,
          priority: Priority.high,
        ),
      );

  @override
  Future<bool> isAllowed() async =>
      !await _isOff() &&
      (await _messaging.getNotificationSettings()).authorizationStatus ==
          AuthorizationStatus.authorized;

  Future<bool> _isOff() async =>
      (await SharedPreferences.getInstance()).getBool(_offKey) ?? false;

  @override
  Future<bool> requestPermission() async {
    final settings = await _messaging.requestPermission();
    if (settings.authorizationStatus != AuthorizationStatus.authorized) {
      return false;
    }
    await (await SharedPreferences.getInstance()).remove(_offKey);
    return true;
  }

  @override
  Future<void> disable(String uid) async {
    await (await SharedPreferences.getInstance()).setBool(_offKey, true);
    await unregister(uid);
    _uid = uid; // Still signed in; reminders check the switch.
  }

  @override
  Future<void> register(String uid) => _quietly(() async {
    _uid = uid;
    if (!await isAllowed()) return;
    await _messaging.register();
    // The event may not repeat for a phone that is already registered.
    final fid = (await SharedPreferences.getInstance()).getString(_fidKey);
    if (fid != null && _uid == uid) await _save(uid, fid);
  });

  Future<void> _registered(String fid) async {
    await (await SharedPreferences.getInstance()).setString(_fidKey, fid);
    if (_uid case final uid?) await _save(uid, fid);
  }

  Future<void> _save(String uid, String fid) =>
      _device(uid, fid).set({'updatedAt': FieldValue.serverTimestamp()});

  DocumentReference<Map<String, dynamic>> _device(String uid, String fid) =>
      _firestore.doc('users/$uid/devices/$fid');

  @override
  Future<void> unregister(String uid) async {
    _uid = null;
    tapped.value = null;
    await _quietly(_local.cancelAll);
    await _quietly(() async {
      final fid = (await SharedPreferences.getInstance()).getString(_fidKey);
      if (fid == null) return;
      await _device(uid, fid).delete().timeout(const Duration(seconds: 5));
    });
    // Also covers a failed delete: FCM stops accepting this installation.
    await _quietly(() async {
      await _messaging.unregister().timeout(const Duration(seconds: 5));
      await (await SharedPreferences.getInstance()).remove(_fidKey);
    });
  }

  @override
  Future<void> scheduleReminders(
    String uid,
    List<WorkPartyReminder> reminders,
  ) => _quietly(() async {
    if (_uid != uid) return;
    await _local.cancelAllPendingNotifications();
    if (await _isOff()) return;
    final alarms = reminderAlarms(reminders, DateTime.now());
    for (final (index, alarm) in alarms.indexed) {
      if (_uid != uid) return;
      await _local.zonedSchedule(
        id: index,
        scheduledDate: tz.TZDateTime.from(alarm.at, tz.UTC),
        notificationDetails: _details(_reminders),
        // A few minutes of drift is fine and needs no exact-alarm permission.
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        title: alarm.title,
        body: alarm.reminder.body,
        payload: '$uid|${alarm.reminder.target.encode()}',
      );
    }
  });

  static Future<void> _quietly(Future<void> Function() action) async {
    try {
      await action();
    } catch (error) {
      debugPrint('Push step failed: ${error.runtimeType}');
    }
  }
}
