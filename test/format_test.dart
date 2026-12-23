import 'package:flutter_test/flutter_test.dart';
import 'package:reresik/src/ui/format.dart';

void main() {
  test('Rupiah dikelompokkan per tiga angka', () {
    expect(formatRupiah(0), 'Rp0');
    expect(formatRupiah(999), 'Rp999');
    expect(formatRupiah(1000), 'Rp1.000');
    expect(formatRupiah(325000), 'Rp325.000');
    expect(formatRupiah(1000000000), 'Rp1.000.000.000');
  });

  test('Tanggal memakai nama bulan Indonesia', () {
    expect(formatDateTime(DateTime(2026, 12, 6, 7, 5)), '6 Des 2026, 07:05');
    expect(formatDateTime(DateTime(2027, 8, 17)), '17 Agu 2027, 00:00');
  });
}
