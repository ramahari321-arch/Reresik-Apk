import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as image;
import 'package:image_picker/image_picker.dart';

import 'capture_file_io.dart'
    if (dart.library.js_interop) 'capture_file_web.dart';
import 'device_report_services.dart';
import 'report.dart';

/// System photo picker. It needs no storage permission.
class DeviceReportGallery implements ReportGallery {
  final _picker = ImagePicker();

  @override
  Future<ReportPhoto?> pick() async {
    final XFile? file;
    try {
      // The size limit also turns HEIC photos into JPEG on Android.
      file = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 92,
      );
    } catch (error) {
      debugPrint('Gallery failed: ${error.runtimeType}');
      throw const ReportFailure('Galeri tidak dapat dibuka. Coba lagi.');
    }
    if (file == null) return null;
    final bytes = await file.readAsBytes();
    if (kIsWeb || defaultTargetPlatform == TargetPlatform.android) {
      // This is the picker's copy in the app cache, never the user's photo.
      try {
        await releaseCaptureFile(file.path);
      } catch (error) {
        debugPrint('Gallery copy not removed: ${error.runtimeType}');
      }
    }
    final result = await compute(readGalleryPhoto, bytes);
    if (result == null) {
      throw const ReportFailure('Foto tidak dapat dibaca. Pilih foto lain.');
    }
    return ReportPhoto(
      result.jpeg,
      result.takenAt ?? DateTime.now().toUtc(),
      fromGallery: true,
    );
  }
}

/// Compresses a chosen photo and reads when it was taken, if it says so.
({Uint8List jpeg, DateTime? takenAt})? readGalleryPhoto(Uint8List bytes) {
  final decoded = image.decodeImage(bytes);
  if (decoded == null) return null;
  final takenAt = _takenAt(decoded.exif);
  final jpeg = compressReportPhoto(decoded);
  return jpeg == null ? null : (jpeg: jpeg, takenAt: takenAt);
}

DateTime? _takenAt(image.ExifData exif) {
  // EXIF writes local time without a zone: `2026:12:24 09:30:00`.
  final text =
      exif.exifIfd['DateTimeOriginal']?.toString() ??
      exif.imageIfd['DateTime']?.toString();
  final match = RegExp(r'^(\d{4}):(\d\d):(\d\d) (\d\d):(\d\d):(\d\d)')
      .firstMatch(text ?? '');
  if (match == null) return null;
  final [year, month, day, hour, minute, second] = [
    for (var group = 1; group <= 6; group++) int.parse(match.group(group)!),
  ];
  final time = DateTime(year, month, day, hour, minute, second);
  // Cameras with an unset clock report years the server refuses.
  return year < 2000 || time.isAfter(DateTime.now()) ? null : time.toUtc();
}
