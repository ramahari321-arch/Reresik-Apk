class FundraisingProgress {
  const FundraisingProgress({
    required this.totalRupiah,
    required this.donorCount,
  });

  factory FundraisingProgress.fromFields(Map<String, Object?>? fields) {
    final total = fields?['donatedRupiah'];
    final count = fields?['donationCount'];
    if (fields == null) {
      throw const FormatException('Progres lama belum tersedia.');
    }
    if (total is! int ||
        count is! int ||
        total < 0 ||
        count < 0 ||
        (count == 0 && total != 0) ||
        (count > 0 && total < count)) {
      throw const FormatException('Progres dana simulasi tidak valid.');
    }
    return FundraisingProgress(totalRupiah: total, donorCount: count);
  }

  final int totalRupiah;
  final int donorCount;

  double fractionOf(int target) => target > 0 ? totalRupiah / target : 0;
  double displayFractionOf(int target) => fractionOf(target).clamp(0.0, 1.0);
}
