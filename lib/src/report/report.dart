import 'dart:typed_data';

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:material_ui/material_ui.dart';

const reportPhotoByteLimit = 1024 * 1024;
const reportDescriptionLimit = 500;
const reportDescriptionByteLimit = 2000;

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

class ReportFailure implements Exception {
  const ReportFailure(this.message);

  final String message;
}

/// Repository knows this attempt did not create a report.
class ReportRejection extends ReportFailure {
  const ReportRejection(super.message);
}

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
