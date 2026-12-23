import 'dart:async';

import 'package:camera/camera.dart';
import 'package:camera_platform_interface/camera_platform_interface.dart'
    show CameraPlatform;
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image/image.dart' as image;
import 'package:material_ui/material_ui.dart';

import 'camera_open_native.dart'
    if (dart.library.js_interop) 'camera_open_web.dart';
import 'capture_file_io.dart'
    if (dart.library.js_interop) 'capture_file_web.dart';
import 'report.dart';

class DeviceReportCamera implements ReportCamera {
  bool _cameraInUse = false;

  @override
  Future<ReportCameraSession> open({ValueListenable<bool>? cancelled}) async {
    if (_cameraInUse) {
      throw const ReportFailure(
        'Kamera masih digunakan. Tunggu sebentar, lalu coba lagi.',
      );
    }
    _cameraInUse = true;
    void release() => _cameraInUse = false;

    VoidCallback? stopWatching;
    try {
      checkCameraOpenCancellation(cancelled);
      if (cancelled != null) stopWatching = watchCameraOpen(cancelled);
      final cameras = await availableCameras();
      checkCameraOpenCancellation(cancelled);
      if (cameras.isEmpty) {
        throw const ReportFailure('Kamera perangkat tidak ditemukan.');
      }
      final selected = cameras.firstWhere(
        (camera) => camera.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );
      final controller = CameraController(
        selected,
        ResolutionPreset.medium,
        enableAudio: false,
      );
      try {
        await controller.initialize();
        checkCameraOpenCancellation(cancelled);
      } catch (_) {
        try {
          await controller.dispose();
        } catch (error) {
          debugPrint('Camera release failed: ${error.runtimeType}');
        }
        rethrow;
      }
      return _DeviceCameraSession(controller, release);
    } on CameraException catch (error) {
      release();
      throw switch (error.code) {
        'CameraAccessDenied' ||
        'CameraAccessDeniedWithoutPrompt' ||
        'CameraAccessRestricted' ||
        'NotAllowedError' ||
        'SecurityError' => const ReportFailure(
          'Izin kamera ditolak. Izinkan kamera di pengaturan perangkat atau browser.',
        ),
        'NotFoundError' => const ReportFailure(
          'Kamera perangkat tidak ditemukan.',
        ),
        _ => const ReportFailure('Kamera gagal dibuka. Coba lagi.'),
      };
    } catch (_) {
      release();
      rethrow;
    } finally {
      stopWatching?.call();
    }
  }
}

class _DeviceCameraSession implements ReportCameraSession {
  _DeviceCameraSession(this._controller, this._release);

  final CameraController _controller;
  final VoidCallback _release;
  Future<void>? _closed;
  bool _takingPicture = false;
  bool _hardwareClosed = false;

  @override
  Widget preview() => CameraPreview(_controller);

  @override
  Future<ReportPhoto> takePhoto() async {
    if (_closed != null || _takingPicture) {
      throw const ReportFailure('Kamera tidak siap mengambil foto.');
    }
    final capturedAt = DateTime.now().toUtc();
    // CameraController.takePicture updates its notifier after awaiting the
    // platform, which can lose the XFile if this session was disposed meanwhile.
    _takingPicture = true;
    final XFile file;
    final bool discarded;
    try {
      file = await CameraPlatform.instance.takePicture(_controller.cameraId);
      discarded = _closed != null;
    } finally {
      _takingPicture = false;
      _releaseIfIdle();
      // Release hardware before file I/O/encoding. Cleanup does not wait for it.
      unawaited(_closeAfterCapture());
    }
    final bytes = await _readAndRelease(file, discard: discarded);
    if (bytes == null) {
      throw const ReportFailure('Pengambilan foto dibatalkan.');
    }
    final jpeg = await compute(_compressPhoto, bytes);
    if (jpeg == null) {
      throw const ReportFailure('Foto gagal diproses. Ambil ulang foto.');
    }
    return ReportPhoto(jpeg, capturedAt);
  }

  @override
  Future<void> close() => _closed ??= _controller.dispose().whenComplete(() {
    _hardwareClosed = true;
    _releaseIfIdle();
  });

  void _releaseIfIdle() {
    // CameraX can still be setting up the native capture after close starts.
    if (_hardwareClosed && !_takingPicture) _release();
  }

  Future<void> _closeAfterCapture() async {
    try {
      await close();
    } catch (error) {
      debugPrint('Camera release failed: ${error.runtimeType}');
    }
  }
}

Future<Uint8List?> _readAndRelease(XFile file, {required bool discard}) async {
  try {
    return discard ? null : await file.readAsBytes();
  } finally {
    try {
      await releaseCaptureFile(file.path);
    } catch (error) {
      debugPrint('Capture file cleanup failed: ${error.runtimeType}');
    }
  }
}

Uint8List? _compressPhoto(Uint8List bytes) {
  final decoded = image.decodeImage(bytes);
  return decoded == null ? null : compressReportPhoto(decoded);
}

/// Upright JPEG without metadata that fits the photo limits.
Uint8List? compressReportPhoto(image.Image decoded) {
  var photo = image.bakeOrientation(decoded);
  photo.exif = image.ExifData();
  if (photo.width > reportPhotoMaxDimension ||
      photo.height > reportPhotoMaxDimension) {
    photo = image.copyResize(
      photo,
      width: photo.width >= photo.height ? reportPhotoMaxDimension : null,
      height: photo.height > photo.width ? reportPhotoMaxDimension : null,
      interpolation: image.Interpolation.average,
    );
  }
  for (final quality in [82, 65, 45]) {
    final jpeg = image.encodeJpg(photo, quality: quality);
    if (jpeg.length <= reportPhotoByteLimit) return jpeg;
  }
  return null;
}

class DeviceReportLocator implements ReportLocator {
  const DeviceReportLocator();

  static const _timeout = Duration(seconds: 20);
  static const _permissionDenied = ReportFailure(
    'Izin lokasi ditolak. Izinkan lokasi di pengaturan perangkat atau browser.',
  );

  @override
  Future<ReportLocation> locate() async =>
      (await _locateFix(requestPermission: true)).location;

  @override
  Future<void> prepareEvidenceLocation() async {
    try {
      if (!kIsWeb) {
        await _checkNativeLocation(requestPermission: true);
        return;
      }
      final permission = await Geolocator.checkPermission().timeout(_timeout);
      if (permission == LocationPermission.deniedForever) {
        throw _permissionDenied;
      }
      if (!_granted(permission)) {
        // Web asks on the first position request. Discard this permission
        // probe; only a new watch started at shutter can supply evidence.
        await _readWebPosition();
      }
    } on TimeoutException {
      throw const ReportFailure('Waktu menyiapkan lokasi habis. Coba lagi.');
    } on PermissionDeniedException {
      throw _permissionDenied;
    } on LocationServiceDisabledException {
      throw const ReportFailure('Aktifkan layanan lokasi, lalu coba lagi.');
    }
  }

  @override
  Future<({ReportLocation location, DateTime fixedAt})> locateFix() =>
      _locateFix(requestPermission: false);

  Future<({ReportLocation location, DateTime fixedAt})> _locateFix({
    required bool requestPermission,
  }) async {
    try {
      final position = await _readPosition(requestPermission: requestPermission)
          .timeout(_timeout);
      final age = DateTime.now().difference(position.timestamp);
      if (age > const Duration(seconds: 60) ||
          age < const Duration(seconds: -5)) {
        throw const ReportFailure(
          'Waktu pembacaan GPS tidak valid. Ambil ulang lokasi.',
        );
      }
      final location = ReportLocation(
        position.latitude,
        position.longitude,
        position.accuracy,
      );
      if (!location.isValid) {
        throw const ReportFailure('Koordinat lokasi tidak valid. Coba lagi.');
      }
      return (location: location, fixedAt: position.timestamp);
    } on TimeoutException {
      throw const ReportFailure('Waktu mengambil lokasi habis. Coba lagi.');
    } on PermissionDeniedException {
      throw _permissionDenied;
    } on LocationServiceDisabledException {
      throw const ReportFailure('Aktifkan layanan lokasi, lalu coba lagi.');
    }
  }

  static const _settings = LocationSettings(
    accuracy: LocationAccuracy.high,
    timeLimit: _timeout,
  );

  Future<Position> _readWebPosition() =>
      Geolocator.getPositionStream(locationSettings: _settings)
          .timeout(_timeout)
          .first;

  Future<Position> _readPosition({required bool requestPermission}) async {
    if (kIsWeb) {
      if (!requestPermission) {
        final permission = await Geolocator.checkPermission();
        if (!_granted(permission) &&
            permission != LocationPermission.unableToDetermine) {
          throw _permissionDenied;
        }
      }
      return _readWebPosition();
    }
    await _checkNativeLocation(requestPermission: requestPermission);
    return Geolocator.getCurrentPosition(locationSettings: _settings);
  }

  Future<void> _checkNativeLocation({required bool requestPermission}) async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw const LocationServiceDisabledException();
    }
    var permission = await Geolocator.checkPermission();
    if (requestPermission && permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (!_granted(permission)) {
      throw const PermissionDeniedException('Izin lokasi ditolak.');
    }
  }

  bool _granted(LocationPermission permission) =>
      permission == LocationPermission.whileInUse ||
      permission == LocationPermission.always;
}
