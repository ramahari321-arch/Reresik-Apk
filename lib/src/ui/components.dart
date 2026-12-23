import 'package:material_ui/material_ui.dart';

import 'theme.dart';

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
              color: Color(0xE6FFFFFF),
            ),
          ),
      ],
    ),
  );
}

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
                color: ReresikColors.softGreen,
                borderRadius: BorderRadius.circular(10),
              ),
              child: SizedBox.square(
                dimension: 40,
                child: Icon(icon, size: 20, color: ReresikColors.primary),
              ),
            ),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Text(
        subtitle,
        style: const TextStyle(color: ReresikColors.mutedText),
      ),
      trailing: const Icon(Icons.chevron_right, color: ReresikColors.mutedText),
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
    final (background, foreground) = switch (status) {
      'Aksi Berjalan' ||
      'Menunggu Verifikasi' => (ReresikColors.softYellow, Color(0xFF6B4A00)),
      'Bukti Ditolak' => (Color(0xFFFBE4E1), Color(0xFF8C2F26)),
      _ => (ReresikColors.softGreen, ReresikColors.header),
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
