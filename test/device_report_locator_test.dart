import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:reresik/src/report/device_report_services.dart';
import 'package:reresik/src/report/report.dart';

class _LocationPlatform extends GeolocatorPlatform {
  Duration age = Duration.zero;
  double latitude = -7;
  double accuracy = 12.5;
  LocationPermission permission = LocationPermission.whileInUse;
  int permissionRequests = 0;
  int positionRequests = 0;

  @override
  Future<bool> isLocationServiceEnabled() async => true;

  @override
  Future<LocationPermission> checkPermission() async => permission;

  @override
  Future<LocationPermission> requestPermission() async {
    permissionRequests++;
    return permission = LocationPermission.whileInUse;
  }

  @override
  Future<Position> getCurrentPosition({
    LocationSettings? locationSettings,
  }) async {
    positionRequests++;
    return Position(
      latitude: latitude,
      longitude: 112,
      timestamp: DateTime.now().subtract(age),
      accuracy: accuracy,
      altitude: 0,
      altitudeAccuracy: 0,
      heading: 0,
      headingAccuracy: 0,
      speed: 0,
      speedAccuracy: 0,
    );
  }
}

void main() {
  const locator = DeviceReportLocator();
  late _LocationPlatform platform;

  setUp(() {
    final original = GeolocatorPlatform.instance;
    platform = _LocationPlatform();
    GeolocatorPlatform.instance = platform;
    addTearDown(() => GeolocatorPlatform.instance = original);
  });

  test('Device GPS accepts recent fixes and small future clock skew', () async {
    for (final age in [
      const Duration(seconds: 59),
      const Duration(seconds: -4),
    ]) {
      platform.age = age;
      final fix = await locator.locate();
      expect(fix.latitude, -7);
      expect(fix.longitude, 112);
      expect(fix.accuracy, 12.5);
    }
  });

  test('Device GPS rejects stale and substantially future fixes', () async {
    for (final age in [
      const Duration(seconds: 61),
      const Duration(seconds: -6),
    ]) {
      platform.age = age;
      await expectLater(locator.locate(), throwsA(isA<ReportFailure>()));
    }
  });

  test('Device GPS rejects invalid coordinates or accuracy', () async {
    platform.latitude = 91;
    await expectLater(locator.locate(), throwsA(isA<ReportFailure>()));
    platform.latitude = -7;
    platform.accuracy = double.infinity;
    await expectLater(locator.locate(), throwsA(isA<ReportFailure>()));
  });

  test(
    'Evidence prepares native permission before requesting a shutter fix',
    () async {
      platform.permission = LocationPermission.denied;
      await locator.prepareEvidenceLocation();
      expect(platform.permissionRequests, 1);
      expect(platform.positionRequests, 0);
      await locator.locateFix();
      expect(platform.permissionRequests, 1);
      expect(platform.positionRequests, 1);

      platform.permission = LocationPermission.denied;
      await expectLater(locator.locateFix(), throwsA(isA<ReportFailure>()));
      expect(platform.permissionRequests, 1);
      expect(platform.positionRequests, 1);
    },
  );
}
