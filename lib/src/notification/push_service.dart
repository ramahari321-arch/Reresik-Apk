import 'package:flutter/foundation.dart';

import 'app_notification.dart';

typedef PushTap = ({String uid, NotificationTarget target});

/// Notifications shown by the phone itself. Null where unsupported (web).
abstract interface class PushService {
  /// Fires when a push arrives while the app is open.
  Listenable get received;

  /// The tap that opened the app, until the shell has handled it.
  ValueNotifier<PushTap?> get tapped;

  /// True when the phone allows them and the user did not turn them off.
  Future<bool> isAllowed();

  /// Shows the system prompt. False when the user refused.
  Future<bool> requestPermission();

  /// Lets the gateway reach this phone for [uid].
  Future<void> register(String uid);

  /// Turns pushes and reminders off until [requestPermission] succeeds.
  Future<void> disable(String uid);

  /// Stops pushes and reminders before another account can sign in.
  Future<void> unregister(String uid);

  /// Replaces every reminder set earlier.
  Future<void> scheduleReminders(String uid, List<WorkPartyReminder> reminders);
}

/// One day and one hour ahead, skipping moments that already passed.
List<({DateTime at, String title, WorkPartyReminder reminder})> reminderAlarms(
  List<WorkPartyReminder> reminders,
  DateTime now,
) => [
  for (final reminder in reminders)
    for (final (lead, title) in const [
      (Duration(days: 1), 'Kerja bakti besok'),
      (Duration(hours: 1), 'Kerja bakti 1 jam lagi'),
    ])
      if (reminder.scheduledAt.subtract(lead) case final at
          when at.isAfter(now))
        (at: at, title: title, reminder: reminder),
];
