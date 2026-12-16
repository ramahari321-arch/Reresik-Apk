import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as image;
import 'package:material_ui/material_ui.dart';
import 'package:reresik/src/report/report.dart';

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

  @override
  Future<ReportLocation> locate() async {
    if (deny) throw const ReportFailure('Izin lokasi ditolak.');
    return const ReportLocation(-7.123456, 112.123456, 12.5);
  }
}

class FakeReportRepository implements ReportRepository {
  int idCalls = 0;
  final submissions = <({String uid, String id, ReportDraft draft})>[];
  Future<void> Function()? onSubmit;

  @override
  String newId(String uid) => '${uid}_${++idCalls}';

  @override
  Future<void> submit(String uid, String id, ReportDraft draft) async {
    submissions.add((uid: uid, id: id, draft: draft));
    await onSubmit?.call();
  }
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
