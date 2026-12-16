import 'dart:async';
import 'dart:js_interop';

import 'package:camera_platform_interface/camera_platform_interface.dart';
import 'package:camera_web/camera_web.dart';
// CameraPlugin accepts a CameraService, but camera_web 0.3.6 does not export
// these types. Keep the version pinned while using this hook.
// ignore: implementation_imports
import 'package:camera_web/src/camera_service.dart';
// ignore: implementation_imports
import 'package:camera_web/src/types/camera_options.dart';
import 'package:flutter/foundation.dart';
import 'package:web/web.dart' as web;

import 'report.dart';

final _media = _ReportCameraMedia();
final _plugin = CameraPlugin(cameraService: _media);

VoidCallback? watchCameraOpen(ValueListenable<bool> cancelled) {
  // Use camera_web's own acquisition service and preview. Its public controller
  // cannot release a stream until initialize() (including video.play()) settles.
  if (CameraPlatform.instance is! CameraPlugin) return null;
  if (_media.cancelled != null) {
    throw const ReportFailure(
      'Kamera masih digunakan. Tunggu sebentar, lalu coba lagi.',
    );
  }
  CameraPlatform.instance = _plugin;
  _media.cancelled = cancelled;
  cancelled.addListener(_media.stopIfCancelled);
  return () {
    cancelled.removeListener(_media.stopIfCancelled);
    _media.cancelled = null;
    _media.acquired = null;
  };
}

class _ReportCameraMedia extends CameraService {
  ValueListenable<bool>? cancelled;
  ({int cameraId, web.MediaStream stream})? acquired;

  @override
  Future<web.MediaStream> getMediaStreamForOptions(
    CameraOptions options, {
    int cameraId = 0,
  }) async {
    final opening = cancelled;
    checkCameraOpenCancellation(opening);
    final stream = await super.getMediaStreamForOptions(
      options,
      cameraId: cameraId,
    );
    if (opening != null) {
      acquired = (cameraId: cameraId, stream: stream);
      stopIfCancelled();
    }
    return stream;
  }

  void stopIfCancelled() {
    final opening = cancelled;
    final media = acquired;
    if (opening?.value != true || media == null) return;
    for (final track in media.stream.getTracks().toDart) {
      track.stop();
    }
    // Enumeration probes have no preview. Let initialize attach any newly
    // returned stream before pausing, so the browser can reject pending play().
    if (media.cameraId == 0) return;
    Timer.run(() async {
      if (cancelled != opening) return;
      try {
        await _plugin.pausePreview(media.cameraId);
      } catch (error) {
        debugPrint(
          'Cancelled camera preview could not pause: ${error.runtimeType}',
        );
      }
    });
  }
}
