import 'dart:async';
import 'dart:io';

import 'package:camera_platform_interface/camera_platform_interface.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:reresik/src/report/device_report_services.dart';
import 'package:reresik/src/report/report.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Cancelled enumeration does not start camera initialization', () async {
    final enumeration = Completer<List<CameraDescription>>();
    final platform = _CameraPlatform()..enumeration = enumeration.future;
    final previous = CameraPlatform.instance;
    CameraPlatform.instance = platform;
    addTearDown(() => CameraPlatform.instance = previous);
    final service = DeviceReportCamera();
    final cancelled = ValueNotifier(false);
    addTearDown(cancelled.dispose);
    final opening = service.open(cancelled: cancelled);
    cancelled.value = true;
    await expectLater(service.open(), throwsA(isA<ReportFailure>()));
    enumeration.complete([_CameraPlatform.description]);
    await expectLater(opening, throwsA(isA<ReportFailure>()));
    expect(platform.creations, 0);
    await (await service.open()).close();
    expect(platform.creations, 1);
  });

  for (final discard in [false, true]) {
    test(
      'Raw cache file is removed on failed processing or discard ($discard)',
      () async {
        final directory = await Directory.systemTemp.createTemp(
          'reresik-camera-',
        );
        addTearDown(() => directory.delete(recursive: true));
        final file = await File('${directory.path}/capture.jpg')
            .writeAsBytes([1, 2, 3]);
        final platform = _CameraPlatform();
        final previous = CameraPlatform.instance;
        CameraPlatform.instance = platform;
        addTearDown(() => CameraPlatform.instance = previous);
        final service = DeviceReportCamera();
        final camera = await service.open();
        addTearDown(camera.close);

        final capture = expectLater(
          camera.takePhoto(),
          throwsA(isA<ReportFailure>()),
        );
        if (discard) {
          await camera.close();
          expect(platform.disposed, isTrue);
          await expectLater(service.open(), throwsA(isA<ReportFailure>()));
        }
        platform.picture.complete(XFile(file.path));
        await capture;
        expect(await file.exists(), isFalse);
        expect(platform.disposed, isTrue);
        await (await service.open()).close();
      },
    );
  }
}

class _CameraPlatform extends CameraPlatform {
  final picture = Completer<XFile>();
  bool disposed = false;
  int creations = 0;
  Future<List<CameraDescription>>? enumeration;
  static const description = CameraDescription(
    name: 'Test camera',
    lensDirection: CameraLensDirection.back,
    sensorOrientation: 0,
  );

  @override
  Future<List<CameraDescription>> availableCameras() async =>
      enumeration ?? [description];

  @override
  Future<int> createCameraWithSettings(
    CameraDescription camera,
    MediaSettings? settings,
  ) async => ++creations;

  @override
  Future<void> initializeCamera(
    int cameraId, {
    ImageFormatGroup imageFormatGroup = ImageFormatGroup.unknown,
  }) async {}

  @override
  Stream<CameraInitializedEvent> onCameraInitialized(int cameraId) =>
      Stream.value(
        CameraInitializedEvent(
          cameraId,
          32,
          32,
          ExposureMode.auto,
          false,
          FocusMode.auto,
          false,
        ),
      );

  @override
  Stream<CameraErrorEvent> onCameraError(int cameraId) =>
      Stream.value(CameraErrorEvent(cameraId, ''));

  @override
  Stream<DeviceOrientationChangedEvent> onDeviceOrientationChanged() =>
      const Stream.empty();

  @override
  Future<XFile> takePicture(int cameraId) => picture.future;

  @override
  Future<void> dispose(int cameraId) async => disposed = true;
}
