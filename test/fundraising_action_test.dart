import 'package:flutter_test/flutter_test.dart';
import 'package:reresik/src/report/fundraising_action.dart';
import 'package:reresik/src/report/work_party_action.dart';

void main() {
  final now = DateTime.utc(2026, 12, 21);

  test('validates fundraising budget and deadline boundaries', () {
    final action = FundraisingAction(
      targetRupiah: 100,
      costBreakdown: [
        FundraisingCost(description: '  Biaya  ', amountRupiah: 100),
      ],
      deadlineAt: now.add(const Duration(days: 365)),
      timeZone: WorkPartyTimeZone.wib,
    );
    expect(action.costBreakdown.single.description, 'Biaya');
    expect(isValidFundraisingAction(action, now), isTrue);
    expect(
      isValidFundraisingAction(
        FundraisingAction(
          targetRupiah: 101,
          costBreakdown: action.costBreakdown,
          deadlineAt: action.deadlineAt,
          timeZone: action.timeZone,
        ),
        now,
      ),
      isFalse,
    );
    expect(
      isValidFundraisingAction(
        FundraisingAction(
          targetRupiah: 6,
          costBreakdown: List.generate(
            6,
            (index) =>
                FundraisingCost(description: 'Biaya $index', amountRupiah: 1),
          ),
          deadlineAt: now.add(const Duration(days: 1)),
          timeZone: WorkPartyTimeZone.wit,
        ),
        now,
      ),
      isFalse,
    );
    expect(
      isValidFundraisingAction(
        FundraisingAction(
          targetRupiah: 100,
          costBreakdown: action.costBreakdown,
          deadlineAt: now,
          timeZone: action.timeZone,
        ),
        now,
      ),
      isFalse,
    );
  });
}
