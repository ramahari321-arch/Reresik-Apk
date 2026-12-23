import 'dart:typed_data';

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:material_ui/material_ui.dart';

import 'work_party_action.dart';
import 'fundraising_action.dart';
import '../ui/format.dart';

const reportPhotoByteLimit = 1024 * 1024;
const reportPhotoMaxDimension = 1280;
const reportDescriptionLimit = 500;
const reportDescriptionByteLimit = 2000;
const reportedStatus = 'Dilaporkan';
const actionInProgressStatus = 'Aksi Berjalan';
const awaitingVerificationStatus = 'Menunggu Verifikasi';
const cleanupRejectedStatus = 'Bukti Ditolak';
const cleanupCompletedStatus = 'Selesai';

enum WasteCategory {
  organic('Organik'),
  plastic('Plastik'),
  construction('Puing Bangunan'),
  hazardous('Berbahaya'),
  mixed('Campuran');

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
  const ReportPhoto(this.jpeg, this.capturedAt, {this.fromGallery = false});

  final Uint8List jpeg;
  final DateTime capturedAt;

  /// Chosen from the phone instead of taken in the app.
  final bool fromGallery;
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
    this.photoFromGallery = false,
    this.action,
    this.fundraisingAction,
    this.fundraisingListingId,
    this.fundraisingPublishedAt,
    this.cleanupEvidence,
    this.cleanupRejection,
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
  final bool photoFromGallery;
  final WorkPartyAction? action;
  final FundraisingAction? fundraisingAction;
  final String? fundraisingListingId;
  final DateTime? fundraisingPublishedAt;
  final CleanupEvidence? cleanupEvidence;
  final ({String note, DateTime decidedAt})? cleanupRejection;
}

const cleanupEvidenceFixWindow = Duration(seconds: 20);
const cleanupEvidenceSuitableDistance = 50.0;
const cleanupEvidenceMaxDistance = 20100000.0;
final _cleanupEvidenceAttemptId = RegExp(r'^[A-Za-z0-9]{20}$');

String cleanupEvidencePhotoPath(String uid, String reportId, String attemptId) {
  if (attemptId.length != 20 ||
      !_cleanupEvidenceAttemptId.hasMatch(attemptId)) {
    throw const ReportFailure('ID percobaan bukti tidak valid.');
  }
  return 'reports/$uid/$reportId/evidence/$attemptId/after.jpg';
}

String cleanupAttemptId(String uid, String reportId, String? path) {
  final parts = path?.split('/');
  if (parts == null ||
      parts.length != 6 ||
      path != cleanupEvidencePhotoPath(uid, reportId, parts[4])) {
    throw const ReportFailure('Foto bukti tidak valid.');
  }
  return parts[4];
}

class CleanupEvidenceDraft {
  const CleanupEvidenceDraft({
    required this.attemptId,
    required this.photo,
    required this.distanceMeters,
    required this.accuracyMeters,
    this.replacesPhotoPath,
  });

  final String attemptId;
  final ReportPhoto photo;
  final double distanceMeters;
  final double accuracyMeters;
  final String? replacesPhotoPath;
}

class CleanupEvidence {
  const CleanupEvidence({
    required this.photoPath,
    required this.capturedAt,
    required this.submittedAt,
    required this.distanceMeters,
    required this.accuracyMeters,
  });

  final String photoPath;
  final DateTime capturedAt;
  final DateTime submittedAt;
  final double distanceMeters;
  final double accuracyMeters;
}

abstract interface class ReportCursor {}

class ReportPage {
  const ReportPage(this.reports, {this.next});

  final List<SavedReport> reports;
  final ReportCursor? next;
}

String formatReportDate(DateTime timestamp) =>
    formatDateTime(timestamp.toLocal());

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

class FundraisingRejection extends ReportFailure {
  const FundraisingRejection(super.message);
}

/// This draft was definitively rejected without an accepted receipt.
class CleanupEvidenceRejection extends ReportFailure {
  const CleanupEvidenceRejection(super.message);
}

typedef WorkPartyResult = ({SavedReport report, bool conflict});
typedef FundraisingResult = ({SavedReport report, bool conflict});
typedef CleanupEvidenceResult = ({SavedReport report, bool conflict});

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

abstract interface class ReportGallery {
  /// Null when the user closes the gallery without choosing.
  Future<ReportPhoto?> pick();
}

abstract interface class ReportLocator {
  Future<ReportLocation> locate();
  Future<void> prepareEvidenceLocation();
  Future<({ReportLocation location, DateTime fixedAt})> locateFix();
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
  Future<FundraisingResult> startFundraising(
    String uid,
    String id,
    FundraisingAction action,
  );
  Future<FundraisingResult?> checkFundraising(
    String uid,
    String id,
    FundraisingAction action,
  );
  Future<Uint8List> loadPhoto(String uid, SavedReport report);
  String newEvidenceAttemptId();
  Future<CleanupEvidenceResult> submitCleanupEvidence(
    String uid,
    String id,
    CleanupEvidenceDraft draft,
  );
  Future<Uint8List> loadCleanupPhoto(String uid, SavedReport report);
}

class ReportServices {
  const ReportServices({
    required this.camera,
    required this.locator,
    required this.repository,
    this.gallery,
  });

  /// Only for the first photo; cleanup evidence always needs the camera.
  final ReportGallery? gallery;
  final ReportCamera camera;
  final ReportLocator locator;
  final ReportRepository repository;
}
