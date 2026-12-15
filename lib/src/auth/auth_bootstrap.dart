import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

import 'auth_service.dart';

Future<AuthService> initializeAuth() async {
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
    return FirebaseAuthService(auth);
  }

  const projectId = String.fromEnvironment('FIREBASE_PROJECT_ID');
  const appId = String.fromEnvironment('FIREBASE_APP_ID');
  const apiKey = String.fromEnvironment('FIREBASE_API_KEY');
  const senderId = String.fromEnvironment('FIREBASE_MESSAGING_SENDER_ID');
  const authDomain = String.fromEnvironment('FIREBASE_AUTH_DOMAIN');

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
    ),
  );
  return FirebaseAuthService(FirebaseAuth.instanceFor(app: app));
}
