import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// What this device already introduced: the slides and each guide step.
class IntroSetting extends ChangeNotifier {
  IntroSetting({this._onboarded = false, Set<String> seen = const {}})
    : _seen = {...seen},
      _silent = false;

  /// Used when storage fails, so nothing returns on every launch.
  IntroSetting.silent() : _onboarded = true, _seen = {}, _silent = true;

  static const onboardedKey = 'onboarding_done';
  static const seenKey = 'guide_steps_seen';

  final bool _silent;
  final Set<String> _seen;
  bool _onboarded;

  bool get onboarded => _onboarded;
  bool isSeen(String step) => _silent || _seen.contains(step);

  static Future<IntroSetting> load() async {
    try {
      final stored = await SharedPreferences.getInstance();
      return IntroSetting(
        onboarded: stored.getBool(onboardedKey) ?? false,
        seen: {...?stored.getStringList(seenKey)},
      );
    } catch (error) {
      debugPrint('Intro setting unavailable: ${error.runtimeType}');
      return IntroSetting.silent();
    }
  }

  Future<void> finishOnboarding() {
    _onboarded = true;
    return _save((stored) => stored.setBool(onboardedKey, true));
  }

  Future<void> markSeen(Iterable<String> steps) {
    _seen.addAll(steps);
    return _saveSeen();
  }

  /// Shows every guide again from its next visit.
  Future<void> resetGuides() {
    _seen.clear();
    return _saveSeen();
  }

  Future<void> _saveSeen() =>
      _save((stored) => stored.setStringList(seenKey, [..._seen]));

  Future<void> _save(Future<bool> Function(SharedPreferences) write) async {
    notifyListeners();
    try {
      await write(await SharedPreferences.getInstance());
    } catch (error) {
      debugPrint('Intro setting not saved: ${error.runtimeType}');
    }
  }
}
