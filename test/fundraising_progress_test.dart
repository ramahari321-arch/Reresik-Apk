import 'package:flutter_test/flutter_test.dart';
import 'package:reresik/src/fundraising/fundraising_progress.dart';

void main() {
  test(
    'progress exceeds target without pretending payment or capping total',
    () {
      final progress = FundraisingProgress(totalRupiah: 120000, donorCount: 3);
      expect(progress.fractionOf(100000), 1.2);
      expect(progress.displayFractionOf(100000), 1);
    },
  );

  test('legacy campaign without aggregate remains unknown, not zero', () {
    expect(() => FundraisingProgress.fromFields(null), throwsFormatException);
    expect(
      () =>
          FundraisingProgress.fromFields({'totalRupiah': -1, 'donorCount': 0}),
      throwsFormatException,
    );
  });

  test('progress rejects inconsistent partial and negative data', () {
    expect(
      () => FundraisingProgress.fromFields({'donatedRupiah': 10}),
      throwsFormatException,
    );
    expect(
      () => FundraisingProgress.fromFields({
        'donatedRupiah': 0,
        'donationCount': 1,
      }),
      throwsFormatException,
    );
  });

  test('progress accepts exact aggregate values', () {
    final progress = FundraisingProgress.fromFields({
      'donatedRupiah': 125000,
      'donationCount': 2,
    });
    expect(progress.totalRupiah, 125000);
    expect(progress.donorCount, 2);
  });
}
