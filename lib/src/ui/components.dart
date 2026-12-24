import 'package:material_ui/material_ui.dart';

import 'format.dart';
import 'theme.dart';

/// App bar title. [large] marks the first page of a tab.
class HeaderTitle extends StatelessWidget {
  const HeaderTitle(this.title, {super.key, this.subtitle, this.large = false});

  final String title;
  final String? subtitle;
  final bool large;

  @override
  Widget build(BuildContext context) => MediaQuery.withClampedTextScaling(
    maxScaleFactor: 1.3,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: large
              ? const TextStyle(
                  fontSize: 26,
                  height: 1.2,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -.6,
                )
              : null,
        ),
        if (subtitle case final subtitle?)
          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w400,
              color: ReresikPalette.of(context).mutedText,
            ),
          ),
      ],
    ),
  );
}

/// Icon on a soft square, used at the start of rows.
class IconTile extends StatelessWidget {
  const IconTile(
    this.icon, {
    super.key,
    this.size = 40,
    this.muted = false,
    this.background,
    this.foreground,
  });

  final IconData icon;
  final double size;

  /// Neutral instead of green, for settings.
  final bool muted;
  final Color? background;
  final Color? foreground;

  @override
  Widget build(BuildContext context) {
    final palette = ReresikPalette.of(context);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: background ?? (muted ? palette.field : palette.softGreen),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(
        icon,
        size: size / 2,
        color: foreground ?? (muted ? palette.mutedText : palette.onSoftGreen),
      ),
    );
  }
}

class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
      child: Text(
        text,
        style: TextStyle(
          color: ReresikPalette.of(context).mutedText,
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
  );
}

/// One line inside a settings card.
class SettingRow extends StatelessWidget {
  const SettingRow({
    super.key,
    required this.icon,
    required this.title,
    required this.onTap,
    this.subtitle,
    this.value,
    this.danger = false,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final String? value;
  final bool danger;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final palette = ReresikPalette.of(context);
    final muted = TextStyle(color: palette.mutedText, fontSize: 12.5);
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      leading: IconTile(
        icon,
        muted: true,
        background: danger ? palette.softRed : null,
        foreground: danger ? palette.onSoftRed : null,
      ),
      title: Text(
        title,
        style: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w500,
          color: danger ? palette.onSoftRed : null,
        ),
      ),
      subtitle: subtitle == null ? null : Text(subtitle!, style: muted),
      trailing: danger
          ? null
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (value case final value?) Text(value, style: muted),
                Icon(Icons.chevron_right, size: 20, color: palette.mutedText),
              ],
            ),
      onTap: onTap,
    );
  }
}

/// Day and month on a small sheet. Pass the wall clock to print.
class DateBadge extends StatelessWidget {
  const DateBadge(this.date, {super.key});

  final DateTime date;

  @override
  Widget build(BuildContext context) {
    final palette = ReresikPalette.of(context);
    // The full schedule is always written beside it.
    return ExcludeSemantics(
      child: MediaQuery.withNoTextScaling(
        child: Container(
          width: 48,
          padding: const EdgeInsets.symmetric(vertical: 6),
          decoration: BoxDecoration(
            color: palette.field,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            children: [
              Text(
                formatMonth(date).toUpperCase(),
                style: TextStyle(
                  color: palette.onSoftRed,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: .8,
                ),
              ),
              Text(
                '${date.day}',
                style: const TextStyle(
                  fontSize: 19,
                  height: 1.2,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Short state with a coloured dot.
class DotLabel extends StatelessWidget {
  const DotLabel(this.text, {super.key, required this.color, this.style});

  final String text;
  final Color color;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Container(
        width: 8,
        height: 8,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
      const SizedBox(width: 6),
      Flexible(
        child: Text(text, style: const TextStyle(fontSize: 13).merge(style)),
      ),
    ],
  );
}

/// Decorative bar; the numbers are always written beside it.
class ThinProgress extends StatelessWidget {
  const ThinProgress(this.value, {super.key});

  final double value;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: value.clamp(0, 1).toDouble()),
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 900),
      curve: Curves.easeOutCubic,
      builder: (context, shown, _) => LinearProgressIndicator(
        value: shown,
        minHeight: 6,
        borderRadius: BorderRadius.circular(3),
      ),
    ),
  );
}

class SearchField extends StatelessWidget {
  const SearchField({
    super.key,
    required this.controller,
    required this.hint,
    required this.onChanged,
  });

  final TextEditingController controller;
  final String hint;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final palette = ReresikPalette.of(context);
    OutlineInputBorder border(Color color, [double width = 1]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(26),
          borderSide: BorderSide(color: color, width: width),
        );
    return TextField(
      controller: controller,
      onChanged: (_) => onChanged(),
      textInputAction: TextInputAction.search,
      style: const TextStyle(fontSize: 15),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(color: palette.mutedText),
        contentPadding: const EdgeInsets.symmetric(vertical: 14),
        prefixIcon: Icon(Icons.search, color: palette.text),
        suffixIcon: controller.text.isEmpty
            ? null
            : IconButton(
                tooltip: 'Hapus pencarian',
                icon: const Icon(Icons.close, size: 20),
                onPressed: () {
                  controller.clear();
                  onChanged();
                },
              ),
        border: border(palette.outline),
        enabledBorder: border(palette.outline),
        focusedBorder: border(palette.primary, 2),
      ),
    );
  }
}

/// Filters that scroll sideways out to the screen edges.
class PillRow extends StatelessWidget {
  const PillRow({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    padding: const EdgeInsets.symmetric(horizontal: 20),
    child: Row(spacing: 8, children: children),
  );
}

class FilterPill extends StatelessWidget {
  const FilterPill({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
    this.dot,
    this.hint,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;
  final Color? dot;

  /// Second line explaining the choice.
  final String? hint;

  @override
  Widget build(BuildContext context) {
    final palette = ReresikPalette.of(context);
    final color = selected ? palette.onSoftGreen : palette.text;
    return Semantics(
      container: true,
      button: true,
      selected: selected,
      child: Material(
        color: selected ? palette.softGreen : palette.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: selected
                ? palette.primary.withValues(alpha: .4)
                : palette.outline,
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 44),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon case final icon?) ...[
                  Icon(icon, size: 18, color: color),
                  const SizedBox(width: 8),
                ],
                if (dot case final dot?) ...[
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: dot,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                ],
                // Loose, so long labels wrap instead of running out.
                Flexible(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        label,
                        style: TextStyle(
                          color: color,
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      if (hint case final hint?)
                        Text(
                          hint,
                          style: TextStyle(color: color, fontSize: 11.5),
                        ),
                    ],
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

class SortMenu<T> extends StatelessWidget {
  const SortMenu({
    super.key,
    required this.value,
    required this.values,
    required this.label,
    required this.onChanged,
  });

  final T value;
  final List<T> values;
  final String Function(T) label;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) => PopupMenuButton<T>(
    tooltip: 'Urutkan',
    initialValue: value,
    onSelected: onChanged,
    itemBuilder: (context) => [
      for (final value in values)
        PopupMenuItem(value: value, child: Text(label(value))),
    ],
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              label(value),
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
            ),
          ),
          const Icon(Icons.expand_more, size: 20),
        ],
      ),
    ),
  );
}

enum NoticeTone { info, success, warning, danger }

/// Message box inside a page. Announced when it appears.
class NoticeBox extends StatelessWidget {
  const NoticeBox(
    this.text, {
    super.key,
    this.icon,
    this.action,
    this.tone = NoticeTone.info,
    this.margin = const EdgeInsets.only(bottom: 12),
  });

  final String text;
  final IconData? icon;
  final Widget? action;
  final NoticeTone tone;
  final EdgeInsets margin;

  @override
  Widget build(BuildContext context) {
    final palette = ReresikPalette.of(context);
    final (background, foreground, fallback) = switch (tone) {
      NoticeTone.info => (palette.field, palette.mutedText, Icons.info_outline),
      NoticeTone.success => (
        palette.softGreen,
        palette.onSoftGreen,
        Icons.check_circle_outline,
      ),
      NoticeTone.warning => (
        palette.softYellow,
        palette.onSoftYellow,
        Icons.warning_amber_outlined,
      ),
      NoticeTone.danger => (
        palette.softRed,
        palette.onSoftRed,
        Icons.error_outline,
      ),
    };
    return Container(
      margin: margin,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(12),
        border: tone == NoticeTone.info
            ? Border.all(color: palette.cardBorder)
            : null,
      ),
      child: Row(
        children: [
          Icon(icon ?? fallback, size: 18, color: foreground),
          const SizedBox(width: 10),
          Expanded(
            child: Semantics(
              liveRegion: true,
              child: Text(
                text,
                style: TextStyle(
                  color: foreground,
                  fontSize: 13.5,
                  height: 1.45,
                ),
              ),
            ),
          ),
          if (action case final action?) ...[const SizedBox(width: 8), action],
        ],
      ),
    );
  }
}

/// Titled card that groups one topic of a detail page.
class SectionCard extends StatelessWidget {
  const SectionCard({
    super.key,
    required this.icon,
    required this.title,
    required this.children,
    this.badge,
  });

  final IconData icon;
  final String title;
  final String? badge;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          Row(
            children: [
              IconTile(icon, size: 34),
              const SizedBox(width: 10),
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              if (badge case final badge?) Pill(badge),
            ],
          ),
          ...children,
        ],
      ),
    ),
  );
}

/// Dark label that stays readable on any photo.
class PhotoCaption extends StatelessWidget {
  const PhotoCaption(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const ShapeDecoration(
      color: Color(0x99000000),
      shape: StadiumBorder(),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      child: Text(
        text,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
  );
}

/// Small label for a kind or state.
class Pill extends StatelessWidget {
  const Pill(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final palette = ReresikPalette.of(context);
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: palette.softGreen,
        shape: const StadiumBorder(),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: Text(
          text,
          style: TextStyle(
            color: palette.onSoftGreen,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

/// Label above its value, with an icon.
class InfoRow extends StatelessWidget {
  const InfoRow(this.icon, this.label, this.value, {super.key});

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final palette = ReresikPalette.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        IconTile(icon, size: 36, muted: true),
        const SizedBox(width: 12),
        Expanded(
          child: Text.rich(
            TextSpan(
              text: '$label\n',
              style: TextStyle(color: palette.mutedText, fontSize: 12.5),
              children: [
                TextSpan(
                  text: value,
                  style: TextStyle(
                    color: palette.text,
                    fontSize: 15,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Rows of facts divided by lines.
class InfoCard extends StatelessWidget {
  const InfoCard({super.key, required this.rows, this.footer});

  final List<Widget> rows;
  final Widget? footer;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (index, row) in rows.indexed) ...[
            if (index > 0)
              Divider(height: 1, color: ReresikPalette.of(context).cardBorder),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: row,
            ),
          ],
          if (footer case final footer?)
            Padding(padding: const EdgeInsets.only(bottom: 12), child: footer),
        ],
      ),
    ),
  );
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.text,
  });

  final IconData icon;
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 48),
    child: Column(
      children: [
        IconTile(icon, size: 56),
        const SizedBox(height: 16),
        Text(
          title,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 4),
        Text(
          text,
          textAlign: TextAlign.center,
          style: TextStyle(color: ReresikPalette.of(context).mutedText),
        ),
      ],
    ),
  );
}

/// Logo and name, for use on photos.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key});

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Container(
        width: 36,
        height: 36,
        padding: const EdgeInsets.all(5),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Image.asset('assets/brand/logo.png', excludeFromSemantics: true),
      ),
      const SizedBox(width: 10),
      const Flexible(
        child: Text(
          'Reresik',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    ],
  );
}

/// Position within a short series of pages.
class PageDots extends StatelessWidget {
  const PageDots({
    super.key,
    required this.count,
    required this.page,
    this.size = 8,
  });

  final int count;
  final int page;
  final double size;

  @override
  Widget build(BuildContext context) {
    final palette = ReresikPalette.of(context);
    return Semantics(
      label: 'Halaman ${page + 1} dari $count',
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var index = 0; index < count; index++)
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              margin: EdgeInsetsDirectional.only(start: index == 0 ? 0 : 6),
              width: index == page ? size * 3 : size,
              height: size,
              decoration: BoxDecoration(
                color: index == page ? palette.primary : palette.outline,
                borderRadius: BorderRadius.circular(size / 2),
              ),
            ),
        ],
      ),
    );
  }
}

/// Page padding that also clears the floating navigation bar.
EdgeInsets pagePadding(
  BuildContext context, [
  EdgeInsets padding = const EdgeInsets.all(20),
]) => padding.copyWith(
  bottom: padding.bottom + MediaQuery.paddingOf(context).bottom,
);

/// White card with a title and a supporting line that opens something.
class CardTile extends StatelessWidget {
  const CardTile({
    super.key,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.icon,
  });

  final String title;
  final String subtitle;
  final VoidCallback? onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Card(
    child: ListTile(
      leading: icon == null ? null : IconTile(icon!),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Text(
        subtitle,
        style: TextStyle(color: ReresikPalette.of(context).mutedText),
      ),
      trailing: Icon(
        Icons.chevron_right,
        color: ReresikPalette.of(context).mutedText,
      ),
      onTap: onTap,
    ),
  );
}

/// Report status with its colour dot. Red marks one that needs new evidence.
class StatusChip extends StatelessWidget {
  const StatusChip(this.status, {super.key});

  final String status;

  @override
  Widget build(BuildContext context) {
    final palette = ReresikPalette.of(context);
    final rejected = status == 'Bukti Ditolak';
    final background = rejected ? palette.softRed : palette.card;
    final foreground = rejected ? palette.onSoftRed : palette.text;
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: background,
        shape: StadiumBorder(side: BorderSide(color: palette.outline)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 6,
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: palette.statusDot(status),
                shape: BoxShape.circle,
              ),
            ),
            Flexible(
              child: Text(
                status,
                semanticsLabel: 'Status: $status',
                style: TextStyle(
                  color: foreground,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
