import 'package:flutter_test/flutter_test.dart';
import 'package:reresik/src/fundraising/simulated_donation.dart';

void main() {
  test('nominal simulasi terbatas target dan satu catatan per akun', () {
    expect(validSimulatedDonationAmount(1, 50000), isTrue);
    expect(validSimulatedDonationAmount(50000, 50000), isTrue);
    expect(validSimulatedDonationAmount(0, 50000), isFalse);
    expect(validSimulatedDonationAmount(50001, 50000), isFalse);
    expect(validSimulatedDonationAmount(1, 0), isFalse);
  });
}
