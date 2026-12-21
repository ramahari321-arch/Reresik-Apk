import 'dart:convert';

import 'work_party_action.dart';

const fundraisingAmountLimit = 1000000000;
const fundraisingCostLimit = 5;
const fundraisingDescriptionLimit = 160;
const fundraisingDescriptionByteLimit = 640;
const fundraisingDeadlineLimit = Duration(days: 365);

class FundraisingCost {
  FundraisingCost({required String description, required this.amountRupiah})
    : description = description.trim();

  final String description;
  final int amountRupiah;
}

class FundraisingAction {
  FundraisingAction({
    required this.targetRupiah,
    required List<FundraisingCost> costBreakdown,
    required DateTime deadlineAt,
    required this.timeZone,
  }) : costBreakdown = List.unmodifiable(costBreakdown),
       deadlineAt = deadlineAt.toUtc();

  static const kind = 'galang_dana';

  final int targetRupiah;
  final List<FundraisingCost> costBreakdown;
  final DateTime deadlineAt;
  final WorkPartyTimeZone timeZone;
}

bool isValidFundraisingAction(FundraisingAction action, DateTime now) =>
    action.targetRupiah >= 1 &&
    action.targetRupiah <= fundraisingAmountLimit &&
    action.costBreakdown.isNotEmpty &&
    action.costBreakdown.length <= fundraisingCostLimit &&
    action.costBreakdown.every(
      (cost) =>
          cost.description.isNotEmpty &&
          cost.description.length <= fundraisingDescriptionLimit &&
          utf8.encode(cost.description).length <=
              fundraisingDescriptionByteLimit &&
          cost.amountRupiah >= 1 &&
          cost.amountRupiah <= fundraisingAmountLimit,
    ) &&
    action.costBreakdown.fold<int>(0, (sum, cost) => sum + cost.amountRupiah) ==
        action.targetRupiah &&
    action.deadlineAt.isAfter(now) &&
    !action.deadlineAt.isAfter(now.add(fundraisingDeadlineLimit));
