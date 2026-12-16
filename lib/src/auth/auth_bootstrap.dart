import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';

import '../report/device_report_services.dart';
import '../report/firebase_report_repository.dart';
import '../report/report.dart';
import 'auth_service.dart';

Future<({AuthService auth, ReportServices? reports})>
initializeFirebase() async {
  const useEmulator = bool.fromEnvironment('RERESIK_AUTH_EMULATOR');
  if (useEmulator) {
    if (!kDebugMode) {
      throw const AuthFailure(
        'Emulator Firebase hanya tersedia dalam mode debug.',
      );
    }
    final app = await Firebase.initializeApp(demoProjectId: 'demo-reresik');
    final auth = FirebaseAuth.instanceFor(app: app);
    // FlutterFire maps localhost to 10.0.2.2 on Android.
    await auth.useAuthEmulator('localhost', 9099);
    return (
      auth: FirebaseAuthService(auth),
      reports: await _initializeReports(
        app,
        'demo-reresik.appspot.com',
        emulator: true,
      ),
    );
  }

  const projectId = String.fromEnvironment('FIREBASE_PROJECT_ID');
  const appId = String.fromEnvironment('FIREBASE_APP_ID');
  const apiKey = String.fromEnvironment('FIREBASE_API_KEY');
  const senderId = String.fromEnvironment('FIREBASE_MESSAGING_SENDER_ID');
  const authDomain = String.fromEnvironment('FIREBASE_AUTH_DOMAIN');
  const storageBucket = String.fromEnvironment('FIREBASE_STORAGE_BUCKET');

  if (projectId.isEmpty ||
      appId.isEmpty ||
      apiKey.isEmpty ||
      senderId.isEmpty) {
    throw const AuthFailure(
      'Firebase belum dikonfigurasi. Ikuti petunjuk di README.',
    );
  }

  final app = await Firebase.initializeApp(
    options: FirebaseOptions(
      projectId: projectId,
      appId: appId,
      apiKey: apiKey,
      messagingSenderId: senderId,
      authDomain: authDomain.isEmpty
          ? '$projectId.firebaseapp.com'
          : authDomain,
      storageBucket: storageBucket.isEmpty ? null : storageBucket,
    ),
  );
  return (
    auth: FirebaseAuthService(FirebaseAuth.instanceFor(app: app)),
    reports: await _initializeReports(app, storageBucket),
  );
}

Future<ReportServices?> _initializeReports(
  FirebaseApp app,
  String bucket, {
  bool emulator = false,
}) async {
  if (bucket.isEmpty ||
      (!kIsWeb && defaultTargetPlatform != TargetPlatform.android)) {
    return null;
  }
  try {
    final firestore = FirebaseFirestore.instanceFor(app: app);
    final storage = FirebaseStorage.instanceFor(app: app, bucket: bucket);
    if (emulator) {
      firestore.useFirestoreEmulator('localhost', 8080);
      await storage.useStorageEmulator('localhost', 9199);
    }
    const retryTime = Duration(seconds: 20);
    storage.setMaxOperationRetryTime(retryTime);
    storage.setMaxUploadRetryTime(retryTime);
    storage.setMaxDownloadRetryTime(retryTime);
    return ReportServices(
      camera: DeviceReportCamera(),
      locator: const DeviceReportLocator(),
      repository: FirebaseReportRepository(firestore, storage),
    );
  } catch (error) {
    debugPrint('Report services initialization failed: ${error.runtimeType}');
    return null;
  }
}
