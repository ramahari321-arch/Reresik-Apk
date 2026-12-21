import 'dart:convert';
import 'dart:typed_data';

import 'report.dart';

enum CleanupDecision { approved, rejected }

class CleanupReviewIntent {
  CleanupReviewIntent(this.decision, String note) : note = note.trim() {
    if ((decision == CleanupDecision.rejected && this.note.isEmpty) ||
        this.note.length > 500 ||
        utf8.encode(this.note).length > 2000) {
      throw const ReportFailure(
        'Catatan penolakan wajib diisi (maksimal 500 unit UTF-16).',
      );
    }
  }

  final CleanupDecision decision;
  final String note;
}

typedef PendingCleanup = ({String ownerUid, SavedReport report});

abstract interface class CleanupReviewRepository {
  Future<({List<PendingCleanup> items, ReportCursor? next})>
  listPendingCleanup({ReportCursor? after});
  Future<PendingCleanup?> getPendingCleanup(String reportId);
  Future<Uint8List> loadReviewPhoto(
    String adminUid,
    PendingCleanup item, {
    required bool after,
    required bool Function() isCurrent,
  });
  Future<bool> decideCleanup(
    String adminUid,
    PendingCleanup item,
    CleanupReviewIntent intent, {
    required bool Function() isCurrent,
  });
}
