import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Light, dark or follow-the-phone choice, kept on this device only.
class ThemeModeSetting extends ValueNotifier<ThemeMode> {
  ThemeModeSetting([super.value = ThemeMode.system]);

  static const storageKey = 'theme_mode';

  /// Falls back to the phone setting when nothing valid is stored.
  static Future<ThemeModeSetting> load() async {
    try {
      final stored = (await SharedPreferences.getInstance()).get(storageKey);
      return ThemeModeSetting(
        ThemeMode.values.where((mode) => mode.name == stored).firstOrNull ??
            ThemeMode.system,
      );
    } catch (error) {
      debugPrint('Theme setting unavailable: ${error.runtimeType}');
      return ThemeModeSetting();
    }
  }

  /// Applies immediately; a failed save only means it resets next launch.
  Future<void> select(ThemeMode mode) async {
    value = mode;
    try {
      await (await SharedPreferences.getInstance()).setString(
        storageKey,
        mode.name,
      );
    } catch (error) {
      debugPrint('Theme setting not saved: ${error.runtimeType}');
    }
  }
}

/// Profile control for [ThemeModeSetting].
class ThemeModePicker extends StatelessWidget {
  const ThemeModePicker({super.key, required this.setting});

  final ThemeModeSetting setting;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text('Tampilan', style: Theme.of(context).textTheme.titleMedium),
      const SizedBox(height: 8),
      ValueListenableBuilder(
        valueListenable: setting,
        builder: (context, mode, _) => SegmentedButton<ThemeMode>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: ThemeMode.system, label: Text('Ikuti HP')),
            ButtonSegment(value: ThemeMode.light, label: Text('Terang')),
            ButtonSegment(value: ThemeMode.dark, label: Text('Gelap')),
          ],
          selected: {mode},
          onSelectionChanged: (choice) => setting.select(choice.single),
        ),
      ),
    ],
  );
}
