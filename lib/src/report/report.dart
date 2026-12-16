import 'dart:typed_data';

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:material_ui/material_ui.dart';

import 'work_party_action.dart';

const reportPhotoByteLimit = 1024 * 1024;
const reportPhotoMaxDimension = 1280;
const reportDescriptionLimit = 500;
const reportDescriptionByteLimit = 2000;
const reportedStatus = 'Dilaporkan';
const actionInProgressStatus = 'Aksi Berjalan';

enum WasteCategory {
  organic('Organik'),
  plastic('Plastik'),
  construction('Puing Bangunan'),
  hazardous('Berbahaya');

  const WasteCategory(this.label);

  final String label;
}

enum WasteVolume {
  small('Kecil'),
  medium('Sedang'),
  large('Besar');

  const WasteVolume(this.label);

  final String label;
}

class ReportLocation {
  const ReportLocation(this.latitude, this.longitude, this.accuracy);

  final double latitude;
  final double longitude;
  final double accuracy;

  bool get isValid =>
      latitude >= -90 &&
      latitude <= 90 &&
      longitude >= -180 &&
      longitude <= 180 &&
      accuracy >= 0 &&
      accuracy <= 40075000;
}

List<Widget> reportGpsAccuracy(ReportLocation location) => [
  Text('Akurasi GPS: ±${location.accuracy.toStringAsFixed(1)} m'),
  const Text(
    'Akurasi ini milik pembacaan GPS asli, bukan ukuran ketepatan titik yang digeser.',
  ),
];

class ReportPhoto {
  const ReportPhoto(this.jpeg, this.capturedAt);

  final Uint8List jpeg;
  final DateTime capturedAt;
}

class ReportDraft {
  const ReportDraft({
    required this.photo,
    required this.location,
    required this.category,
    required this.volume,
    required this.description,
  });

  final ReportPhoto photo;
  final ReportLocation location;
  final WasteCategory category;
  final WasteVolume volume;
  final String description;
}

class SavedReport {
  const SavedReport({
    required this.id,
    required this.category,
    required this.volume,
    required this.status,
    required this.description,
    required this.location,
    required this.capturedAt,
    required this.createdAt,
    required this.photoPath,
    this.action,
  });

  final String id;
  final String category;
  final String volume;
  final String status;
  final String description;
  final ReportLocation location;
  final DateTime capturedAt;
  final DateTime createdAt;
  final String? photoPath;
  final WorkPartyAction? action;
}

abstract interface class ReportCursor {}

class ReportPage {
  const ReportPage(this.reports, {this.next});

  final List<SavedReport> reports;
  final ReportCursor? next;
}

String formatReportDate(BuildContext context, DateTime timestamp) {
  final localizations = MaterialLocalizations.of(context);
  final date = timestamp.toLocal();
  final time = localizations.formatTimeOfDay(
    TimeOfDay.fromDateTime(date),
    alwaysUse24HourFormat: true,
  );
  return '${localizations.formatShortDate(date)}, $time';
}

class ReportFailure implements Exception {
  const ReportFailure(this.message);

  final String message;
}

/// Repository knows this attempt did not create a report.
class ReportRejection extends ReportFailure {
  const ReportRejection(super.message);
}

/// Repository knows this attempt did not save an action.
class WorkPartyRejection extends ReportFailure {
  const WorkPartyRejection(super.message);
}

typedef WorkPartyResult = ({SavedReport report, bool conflict});

abstract interface class ReportCamera {
  Future<ReportCameraSession> open({ValueListenable<bool>? cancelled});
}

void checkCameraOpenCancellation(ValueListenable<bool>? cancelled) {
  if (cancelled?.value == true) {
    throw const ReportFailure('Pembukaan kamera dibatalkan.');
  }
}

abstract interface class ReportCameraSession {
  Widget preview();
  Future<ReportPhoto> takePhoto();
  Future<void> close();
}

abstract interface class ReportLocator {
  Future<ReportLocation> locate();
}

abstract interface class ReportRepository {
  String newId(String uid);
  Future<void> submit(String uid, String id, ReportDraft draft);
  Future<ReportPage> listOwn(String uid, {ReportCursor? after});
  Future<SavedReport?> getOwn(String uid, String id);
  Future<WorkPartyResult> startWorkParty(
    String uid,
    String id,
    WorkPartyAction action,
  );
  Future<WorkPartyResult?> checkWorkParty(
    String uid,
    String id,
    WorkPartyAction action,
  );
  Future<Uint8List> loadPhoto(String uid, SavedReport report);
}

class ReportServices {
  const ReportServices({
    required this.camera,
    required this.locator,
    required this.repository,
  });

  final ReportCamera camera;
  final ReportLocator locator;
  final ReportRepository repository;
}
