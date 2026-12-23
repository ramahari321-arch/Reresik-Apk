import 'package:material_ui/material_ui.dart';

/// Number that counts up from zero, and later from its previous value.
/// Screen readers hear only the final amount.
class CountUp extends StatelessWidget {
  const CountUp(this.value, {super.key, required this.format, this.style});

  final int value;
  final String Function(int value) format;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final label = format(value);
    if (MediaQuery.disableAnimationsOf(context)) {
      return Text(label, style: style);
    }
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: value.toDouble()),
      duration: const Duration(milliseconds: 900),
      curve: Curves.easeOutCubic,
      builder: (context, shown, _) =>
          Text(format(shown.round()), semanticsLabel: label, style: style),
    );
  }
}

/// `+Rp25.000` that floats up and fades once after a donation.
class AddedAmount extends StatelessWidget {
  const AddedAmount(this.text, {super.key, required this.style});

  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return const SizedBox.shrink();
    return ExcludeSemantics(
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 1800),
        builder: (context, progress, child) => Opacity(
          // Fully visible first, then fading over the last third.
          opacity: ((1 - progress) * 3).clamp(0, 1),
          child: Transform.translate(
            offset: Offset(0, -14 * Curves.easeOut.transform(progress)),
            child: child,
          ),
        ),
        child: Text(text, style: style),
      ),
    );
  }
}
