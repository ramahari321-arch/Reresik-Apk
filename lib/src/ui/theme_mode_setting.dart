import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'components.dart';
import 'theme.dart';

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

  static const _options = [
    (ThemeMode.system, 'Ikuti HP', Icons.smartphone),
    (ThemeMode.light, 'Terang', Icons.light_mode_outlined),
    (ThemeMode.dark, 'Gelap', Icons.dark_mode_outlined),
  ];

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SectionLabel('Tampilan'),
      ValueListenableBuilder(
        valueListenable: setting,
        builder: (context, mode, _) => Row(
          spacing: 8,
          children: [
            for (final (value, label, icon) in _options)
              Expanded(
                child: _ThemeOption(
                  label: label,
                  icon: icon,
                  selected: value == mode,
                  onTap: () => setting.select(value),
                ),
              ),
          ],
        ),
      ),
    ],
  );
}

class _ThemeOption extends StatelessWidget {
  const _ThemeOption({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = ReresikPalette.of(context);
    final color = selected ? palette.onSoftGreen : palette.mutedText;
    return Semantics(
      container: true,
      inMutuallyExclusiveGroup: true,
      checked: selected,
      child: Material(
        color: selected ? palette.softGreen : palette.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: selected ? palette.primary : palette.cardBorder,
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
            child: Column(
              children: [
                Icon(icon, size: 20, color: color),
                const SizedBox(height: 6),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    style: TextStyle(
                      color: color,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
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
