import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as image;
import 'package:material_ui/material_ui.dart';
import 'package:reresik/src/report/report.dart';
import 'package:reresik/src/report/work_party_action.dart';
import 'package:reresik/src/report/fundraising_action.dart';

class FakeReportCamera implements ReportCamera {
  FakeReportCameraSession? session;
  Future<ReportCameraSession> Function()? onOpen;
  ValueListenable<bool>? openingCancellation;

  @override
  Future<ReportCameraSession> open({ValueListenable<bool>? cancelled}) async {
    openingCancellation = cancelled;
    if (onOpen case final open?) return open();
    return session = FakeReportCameraSession();
  }
}

class FakeReportGallery implements ReportGallery {
  Future<ReportPhoto?> Function()? onPick;

  @override
  Future<ReportPhoto?> pick() async => onPick == null ? null : onPick!();
}

class FakeReportCameraSession implements ReportCameraSession {
  bool closed = false;
  Future<ReportPhoto> Function()? onCapture;

  @override
  Widget preview() => const Text('Kamera uji');

  @override
  Future<ReportPhoto> takePhoto() async {
    if (onCapture case final capture?) return capture();
    return ReportPhoto(
      image.encodeJpg(image.Image(width: 12, height: 8)),
      DateTime.utc(2026, 12, 15),
    );
  }

  @override
  Future<void> close() async => closed = true;
}

class FakeReportLocator implements ReportLocator {
  bool deny = false;
  Future<ReportLocation> Function()? onLocate;
  Future<void> Function()? onPrepareEvidenceLocation;
  DateTime Function() fixTime = DateTime.now;

  @override
  Future<ReportLocation> locate() async {
    if (deny) throw const ReportFailure('Izin lokasi ditolak.');
    if (onLocate case final locate?) return locate();
    return const ReportLocation(-7.123456, 112.123456, 12.5);
  }

  @override
  Future<void> prepareEvidenceLocation() async =>
      await onPrepareEvidenceLocation?.call();

  @override
  Future<({ReportLocation location, DateTime fixedAt})> locateFix() async =>
      (location: await locate(), fixedAt: fixTime());
}

class FakeReportRepository implements ReportRepository {
  int idCalls = 0;
  final submissions = <({String uid, String id, ReportDraft draft})>[];
  final listCalls = <({String uid, ReportCursor? after})>[];
  final detailCalls = <({String uid, String id})>[];
  final actionCalls = <({String uid, String id, WorkPartyAction action})>[];
  final actionChecks = <({String uid, String id, WorkPartyAction action})>[];
  final fundraisingCalls =
      <({String uid, String id, FundraisingAction action})>[];
  final fundraisingChecks =
      <({String uid, String id, FundraisingAction action})>[];
  Future<FundraisingResult> Function(String, String, FundraisingAction)?
  onStartFundraising;
  Future<FundraisingResult?> Function(String, String, FundraisingAction)?
  onCheckFundraising;
  final photoCalls = <({String uid, String id})>[];
  Future<void> Function()? onSubmit;
  Future<ReportPage> Function(String uid, ReportCursor? after)? onList;
  Future<SavedReport?> Function(String uid, String id)? onGet;
  Future<WorkPartyResult> Function(
    String uid,
    String id,
    WorkPartyAction action,
  )?
  onStartWorkParty;
  Future<WorkPartyResult?> Function(
    String uid,
    String id,
    WorkPartyAction action,
  )?
  onCheckWorkParty;
  Future<Uint8List> Function(String uid, SavedReport report)? onPhoto;
  Future<CleanupEvidenceResult> Function(String, String, CleanupEvidenceDraft)?
  onSubmitCleanupEvidence;

  @override
  String newId(String uid) => '${uid}_${++idCalls}';

  @override
  Future<void> submit(String uid, String id, ReportDraft draft) async {
    submissions.add((uid: uid, id: id, draft: draft));
    await onSubmit?.call();
  }

  @override
  Future<ReportPage> listOwn(String uid, {ReportCursor? after}) async {
    listCalls.add((uid: uid, after: after));
    return await onList?.call(uid, after) ?? const ReportPage([]);
  }

  @override
  Future<SavedReport?> getOwn(String uid, String id) async {
    detailCalls.add((uid: uid, id: id));
    if (onGet case final get?) return get(uid, id);
    for (final submission in submissions.reversed) {
      if (submission.uid != uid || submission.id != id) continue;
      final draft = submission.draft;
      return SavedReport(
        id: id,
        category: draft.category.label,
        volume: draft.volume.label,
        status: 'Dilaporkan',
        description: draft.description,
        location: draft.location,
        capturedAt: draft.photo.capturedAt,
        createdAt: draft.photo.capturedAt,
        photoPath: 'reports/$uid/$id/before.jpg',
      );
    }
    return null;
  }

  @override
  Future<WorkPartyResult> startWorkParty(
    String uid,
    String id,
    WorkPartyAction action,
  ) async {
    actionCalls.add((uid: uid, id: id, action: action));
    return onStartWorkParty!(uid, id, action);
  }

  @override
  Future<WorkPartyResult?> checkWorkParty(
    String uid,
    String id,
    WorkPartyAction action,
  ) async {
    actionChecks.add((uid: uid, id: id, action: action));
    return onCheckWorkParty?.call(uid, id, action);
  }

  @override
  Future<FundraisingResult> startFundraising(
    String uid,
    String id,
    FundraisingAction action,
  ) async {
    fundraisingCalls.add((uid: uid, id: id, action: action));
    return onStartFundraising!(uid, id, action);
  }

  @override
  Future<FundraisingResult?> checkFundraising(
    String uid,
    String id,
    FundraisingAction action,
  ) async {
    fundraisingChecks.add((uid: uid, id: id, action: action));
    return onCheckFundraising?.call(uid, id, action);
  }

  @override
  Future<Uint8List> loadPhoto(String uid, SavedReport report) async {
    photoCalls.add((uid: uid, id: report.id));
    if (onPhoto case final load?) return load(uid, report);
    return (await FakeReportCameraSession().takePhoto()).jpeg;
  }

  @override
  String newEvidenceAttemptId() => (++idCalls).toString().padLeft(20, '0');

  @override
  Future<CleanupEvidenceResult> submitCleanupEvidence(
    String uid,
    String id,
    CleanupEvidenceDraft draft,
  ) => onSubmitCleanupEvidence!(uid, id, draft);

  @override
  Future<Uint8List> loadCleanupPhoto(String uid, SavedReport report) =>
      loadPhoto(uid, report);
}

ReportServices fakeReportServices({
  FakeReportCamera? camera,
  FakeReportLocator? locator,
  FakeReportRepository? repository,
}) => ReportServices(
  camera: camera ?? FakeReportCamera(),
  locator: locator ?? FakeReportLocator(),
  repository: repository ?? FakeReportRepository(),
);
