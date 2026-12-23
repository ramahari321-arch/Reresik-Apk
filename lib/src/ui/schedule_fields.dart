import 'package:material_ui/material_ui.dart';

String _two(int value) => value.toString().padLeft(2, '0');

/// Date chosen from a calendar. The controller holds `DD-MM-YYYY`.
class DateField extends StatelessWidget {
  const DateField({
    super.key,
    required this.controller,
    required this.label,
    required this.validator,
    this.enabled = true,
  });

  final TextEditingController controller;
  final String label;
  final FormFieldValidator<String> validator;
  final bool enabled;

  Future<void> _pick(BuildContext context) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    // The furthest day the forms and the server accept.
    final last = today.add(const Duration(days: 365));
    final parts = controller.text.split('-').map(int.tryParse).toList();
    var initial = today;
    if (parts case [final day?, final month?, final year?]) {
      final chosen = DateTime(year, month, day);
      if (!chosen.isBefore(today) && !chosen.isAfter(last)) initial = chosen;
    }
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: today,
      lastDate: last,
      helpText: label,
    );
    if (picked == null) return;
    controller.text =
        '${_two(picked.day)}-${_two(picked.month)}-${picked.year}';
  }

  @override
  Widget build(BuildContext context) => _PickerField(
    controller: controller,
    label: label,
    hint: 'Pilih tanggal',
    icon: Icons.calendar_month_outlined,
    enabled: enabled,
    validator: validator,
    onTap: () => _pick(context),
  );
}

/// Time chosen from a 24-hour clock. The controller holds `HH:mm`.
class TimeField extends StatelessWidget {
  const TimeField({
    super.key,
    required this.controller,
    required this.label,
    required this.validator,
    this.enabled = true,
  });

  final TextEditingController controller;
  final String label;
  final FormFieldValidator<String> validator;
  final bool enabled;

  Future<void> _pick(BuildContext context) async {
    final parts = controller.text.split(':').map(int.tryParse).toList();
    final initial = switch (parts) {
      [final hour?, final minute?] when hour < 24 && minute < 60 => TimeOfDay(
        hour: hour,
        minute: minute,
      ),
      _ => const TimeOfDay(hour: 8, minute: 0),
    };
    final picked = await showTimePicker(
      context: context,
      initialTime: initial,
      helpText: label,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (picked == null) return;
    controller.text = '${_two(picked.hour)}:${_two(picked.minute)}';
  }

  @override
  Widget build(BuildContext context) => _PickerField(
    controller: controller,
    label: label,
    hint: 'Pilih jam',
    icon: Icons.schedule,
    enabled: enabled,
    validator: validator,
    onTap: () => _pick(context),
  );
}

class _PickerField extends StatelessWidget {
  const _PickerField({
    required this.controller,
    required this.label,
    required this.hint,
    required this.icon,
    required this.enabled,
    required this.validator,
    required this.onTap,
  });

  final TextEditingController controller;
  final String label;
  final String hint;
  final IconData icon;
  final bool enabled;
  final FormFieldValidator<String> validator;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => TextFormField(
    controller: controller,
    enabled: enabled,
    readOnly: true,
    showCursor: false,
    enableInteractiveSelection: false,
    onTap: onTap,
    decoration: InputDecoration(
      labelText: label,
      hintText: hint,
      suffixIcon: Icon(icon),
    ),
    validator: validator,
  );
}
