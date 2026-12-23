/// Tabs inside Aksi Saya.
enum ActivityView {
  reports('Laporan'),
  joined('Diikuti'),
  donations('Donasi'),
  invitations('Undangan');

  const ActivityView(this.label);

  final String label;
}
