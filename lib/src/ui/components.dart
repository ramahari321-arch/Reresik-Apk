import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// Dark-to-green header with rounded lower corners, for `flexibleSpace`.
class HeaderBackground extends StatelessWidget {
  const HeaderBackground({super.key});

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
        colors: [
          ReresikPalette.of(context).headerStart,
          ReresikPalette.of(context).headerEnd,
        ],
      ),
      borderRadius: const BorderRadius.vertical(bottom: Radius.circular(20)),
      boxShadow: [
        BoxShadow(
          color: ReresikPalette.of(context).shadow,
          blurRadius: 12,
          offset: const Offset(0, 3),
        ),
      ],
    ),
    child: const SizedBox.expand(),
  );
}

/// App bar title with the short explanation used by every mockup header.
class HeaderTitle extends StatelessWidget {
  const HeaderTitle(this.title, {super.key, this.subtitle});

  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) => MediaQuery.withClampedTextScaling(
    maxScaleFactor: 1.3,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
        if (subtitle case final subtitle?)
          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w400,
              color: Colors.white,
            ),
          ),
      ],
    ),
  );
}

/// Leaf mark and name, for use on photos.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key});

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: const Color(0x40FFFFFF),
          borderRadius: BorderRadius.circular(12),
        ),
        child: const Icon(Icons.eco_outlined, size: 20, color: Colors.white),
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
  EdgeInsets padding = const EdgeInsets.all(24),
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
      leading: icon == null
          ? null
          : DecoratedBox(
              decoration: BoxDecoration(
                color: ReresikPalette.of(context).softGreen,
                borderRadius: BorderRadius.circular(10),
              ),
              child: SizedBox.square(
                dimension: 40,
                child: Icon(
                  icon,
                  size: 20,
                  color: ReresikPalette.of(context).onSoftGreen,
                ),
              ),
            ),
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

/// Report status label. Yellow marks a status that needs someone to act.
class StatusChip extends StatelessWidget {
  const StatusChip(this.status, {super.key});

  final String status;

  @override
  Widget build(BuildContext context) {
    final palette = ReresikPalette.of(context);
    final (background, foreground) = switch (status) {
      'Aksi Berjalan' ||
      'Menunggu Verifikasi' => (palette.softYellow, palette.onSoftYellow),
      'Bukti Ditolak' => (palette.softRed, palette.onSoftRed),
      _ => (palette.softGreen, palette.onSoftGreen),
    };
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: background,
        shape: const StadiumBorder(),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Text(
          status,
          semanticsLabel: 'Status: $status',
          style: TextStyle(
            color: foreground,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}
