const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', //
  'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des',
];

/// `500000` becomes `Rp500.000`.
String formatRupiah(int amount) {
  final digits = amount.abs().toString();
  final grouped = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) grouped.write('.');
    grouped.write(digits[i]);
  }
  return '${amount < 0 ? '-' : ''}Rp$grouped';
}

/// `22 Des 2026, 10:04` for the date's own wall clock.
String formatDateTime(DateTime date) {
  String twoDigits(int value) => value.toString().padLeft(2, '0');
  return '${date.day} ${_months[date.month - 1]} ${date.year}, '
      '${twoDigits(date.hour)}:${twoDigits(date.minute)}';
}

String formatMonth(DateTime date) => _months[date.month - 1];

/// `325000` becomes `Rp325rb`, `1200000` becomes `Rp1,2jt`. Never rounds up.
String formatRupiahShort(int amount) {
  if (amount >= 1000000) {
    final tenths = amount ~/ 100000;
    final rest = tenths % 10;
    return 'Rp${tenths ~/ 10}${rest == 0 ? '' : ',$rest'}jt';
  }
  return amount >= 1000 ? 'Rp${amount ~/ 1000}rb' : formatRupiah(amount);
}

/// `3 jam lalu`, or the date once it is a week old.
String formatRelative(DateTime time, {DateTime? now}) {
  final age = (now ?? DateTime.now()).difference(time);
  if (age.inMinutes < 1) return 'Baru saja';
  if (age.inHours < 1) return '${age.inMinutes} menit lalu';
  if (age.inDays < 1) return '${age.inHours} jam lalu';
  if (age.inDays < 7) return '${age.inDays} hari lalu';
  return formatDateTime(time.toLocal()).split(',').first;
}

String formatTimeLeft(DateTime deadline, {DateTime? now}) {
  final left = deadline.difference(now ?? DateTime.now());
  if (left <= Duration.zero) return 'Berakhir';
  if (left.inHours < 1) return 'Kurang dari 1 jam lagi';
  if (left.inDays < 1) return '${left.inHours} jam lagi';
  return '${left.inDays} hari lagi';
}

String greetingFor(DateTime now) => switch (now.hour) {
  < 11 => 'Selamat pagi',
  < 15 => 'Selamat siang',
  < 18 => 'Selamat sore',
  _ => 'Selamat malam',
};
