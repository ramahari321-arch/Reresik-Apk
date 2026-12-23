import 'dart:convert';

import '../ui/format.dart';

const workPartyScheduleLimit = Duration(days: 365);
const workPartyMeetingPointLimit = 160;
const workPartyMeetingPointByteLimit = 640;
const workPartyQuotaLimit = 100;

final _datePattern = RegExp(r'[0-9]{2}-[0-9]{2}-[0-9]{4}');
final _timePattern = RegExp(r'[0-9]{2}:[0-9]{2}');
final _quotaPattern = RegExp(r'[0-9]{1,3}');

enum WorkPartyTimeZone {
  wib('WIB', 7),
  wita('WITA', 8),
  wit('WIT', 9);

  const WorkPartyTimeZone(this.label, this._hoursAheadOfUtc);

  final String label;
  final int _hoursAheadOfUtc;

  Duration get _offset => Duration(hours: _hoursAheadOfUtc);

  /// The phone's own zone, or null outside Indonesia.
  static WorkPartyTimeZone? get current => values
      .where((zone) => zone._offset == DateTime.now().timeZoneOffset)
      .firstOrNull;

  DateTime? parseSchedule(String date, String time) {
    final day = parseWorkPartyDate(date);
    final timeOfDay = parseWorkPartyTime(time);
    if (day == null || timeOfDay == null) return null;
    return day.add(timeOfDay).subtract(_offset);
  }

  /// Local date and time to print; not a real UTC moment.
  DateTime wallClock(DateTime time) => time.toUtc().add(_offset);

  String formatSchedule(DateTime scheduledAt) =>
      '${formatDateTime(wallClock(scheduledAt))} $label';
}

bool _matchesEntire(RegExp pattern, String input) =>
    pattern.matchAsPrefix(input)?.end == input.length;

DateTime? parseWorkPartyDate(String date) {
  if (!_matchesEntire(_datePattern, date)) return null;
  final day = int.parse(date.substring(0, 2));
  final month = int.parse(date.substring(3, 5));
  final year = int.parse(date.substring(6));
  if (year == 0) return null;
  // UTC is a placeholder for wall-clock components. Reject DateTime rollover.
  final wallClock = DateTime.utc(year, month, day);
  return wallClock.month == month && wallClock.day == day ? wallClock : null;
}

Duration? parseWorkPartyTime(String time) {
  if (!_matchesEntire(_timePattern, time)) return null;
  final hour = int.parse(time.substring(0, 2));
  final minute = int.parse(time.substring(3));
  return hour <= 23 && minute <= 59
      ? Duration(hours: hour, minutes: minute)
      : null;
}

bool isValidWorkPartySchedule(DateTime scheduledAt, DateTime now) =>
    scheduledAt.isAfter(now) &&
    !scheduledAt.isAfter(now.add(workPartyScheduleLimit));

bool isValidWorkPartyMeetingPoint(String meetingPoint) =>
    meetingPoint.isNotEmpty &&
    // Firestore Rules string.size() counts UTF-16 code units.
    meetingPoint.length <= workPartyMeetingPointLimit &&
    utf8.encode(meetingPoint).length <= workPartyMeetingPointByteLimit;

int? parseWorkPartyQuota(String input) {
  if (!_matchesEntire(_quotaPattern, input)) return null;
  final value = int.parse(input);
  return value >= 1 && value <= workPartyQuotaLimit ? value : null;
}

class WorkPartyAction {
  WorkPartyAction({
    required DateTime scheduledAt,
    required this.timeZone,
    required String meetingPoint,
    required this.volunteerQuota,
  }) : scheduledAt = scheduledAt.toUtc(),
       meetingPoint = meetingPoint.trim();

  static const kind = 'kerja_bakti';

  final DateTime scheduledAt;
  final WorkPartyTimeZone timeZone;
  final String meetingPoint;
  final int volunteerQuota;
}
