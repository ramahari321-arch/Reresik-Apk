import 'package:firebase_auth/firebase_auth.dart';

import 'reset_email_client.dart';

class ReresikUser {
  const ReresikUser({required this.uid, required this.email, this.name});

  final String uid;
  final String email;
  final String? name;
}

abstract interface class AuthService {
  Stream<ReresikUser?> get users;
  Future<void> signIn({required String email, required String password});
  Future<void> register({
    required String name,
    required String email,
    required String password,
  });
  Future<void> signOut();

  Future<void> updateName(String name);

  /// Asks for the current password again, so an unlocked phone is not enough
  /// to take over the account.
  Future<void> changePassword({required String current, required String next});

  /// Emails a reset link. Succeeds for unknown addresses too, so nobody can
  /// find out here who has an account.
  Future<void> sendPasswordReset(String email);
}

abstract interface class AdminAuth {
  Stream<String?> get tokenUsers;
  String? get currentUid;
  Future<bool> hasAdminClaim(String uid, {bool refresh = false});
}

/// Shortest password accepted when one is created.
const minimumPasswordLength = 8;

class AuthFailure implements Exception {
  const AuthFailure(this.message);

  final String message;
}

class WrongPasswordFailure extends AuthFailure {
  const WrongPasswordFailure() : super('Kata sandi lama salah.');
}

class ProfileUpdateFailure implements Exception {
  const ProfileUpdateFailure();
}

class FirebaseAuthService implements AuthService, AdminAuth {
  FirebaseAuthService(this._auth, {this._resetEmail});

  final FirebaseAuth _auth;
  final ResetEmailClient? _resetEmail;

  @override
  Stream<String?> get tokenUsers =>
      _auth.idTokenChanges().map((user) => user?.uid);

  @override
  String? get currentUid => _auth.currentUser?.uid;

  @override
  Future<bool> hasAdminClaim(String uid, {bool refresh = false}) async {
    final user = _auth.currentUser;
    if (user == null || user.uid != uid) return false;
    final token = await user.getIdTokenResult(refresh);
    final claim = token.claims?['admin'];
    return currentUid == uid && claim is bool && claim;
  }

  @override
  Stream<ReresikUser?> get users => _auth.userChanges().map(
    (user) => user == null
        ? null
        : ReresikUser(
            uid: user.uid,
            email: user.email ?? '',
            name: user.displayName,
          ),
  );

  @override
  Future<void> signIn({required String email, required String password}) =>
      _translateErrors(() async {
        await _auth.signInWithEmailAndPassword(
          email: email,
          password: password,
        );
      });

  @override
  Future<void> register({
    required String name,
    required String email,
    required String password,
  }) => _translateErrors(() async {
    final credential = await _auth.createUserWithEmailAndPassword(
      email: email,
      password: password,
    );
    try {
      await credential.user!.updateDisplayName(name);
    } on FirebaseAuthException {
      throw const ProfileUpdateFailure();
    }
  });

  @override
  Future<void> signOut() => _translateErrors(_auth.signOut);

  @override
  Future<void> updateName(String name) => _translateErrors(() async {
    final user = _auth.currentUser;
    if (user == null) throw const AuthFailure('Masuk lagi, lalu coba ulang.');
    // userChanges() announces the new name to every page.
    await user.updateDisplayName(name);
  });

  @override
  Future<void> changePassword({
    required String current,
    required String next,
  }) => _translateErrors(() async {
    final user = _auth.currentUser;
    final email = user?.email;
    if (user == null || email == null) {
      throw const AuthFailure('Masuk lagi, lalu coba ulang.');
    }
    try {
      await user.reauthenticateWithCredential(
        EmailAuthProvider.credential(email: email, password: current),
      );
    } on FirebaseAuthException catch (error) {
      if (error.code == 'invalid-credential' ||
          error.code == 'wrong-password') {
        throw const WrongPasswordFailure();
      }
      rethrow;
    }
    await user.updatePassword(next);
  });

  @override
  Future<void> sendPasswordReset(String email) => _translateErrors(() async {
    if (await _resetEmail?.send(email) ?? false) return;
    await _auth.setLanguageCode('id');
    try {
      await _auth.sendPasswordResetEmail(email: email);
    } on FirebaseAuthException catch (error) {
      if (error.code != 'user-not-found') rethrow;
    }
  });

  Future<void> _translateErrors(Future<void> Function() action) async {
    try {
      await action();
    } on FirebaseAuthException catch (error) {
      throw AuthFailure(switch (error.code) {
        'invalid-credential' ||
        'wrong-password' ||
        'user-not-found' => 'Email atau kata sandi salah.',
        'invalid-email' => 'Format email tidak valid.',
        'email-already-in-use' => 'Email ini sudah terdaftar.',
        'weak-password' => 'Kata sandi belum memenuhi syarat.',
        'network-request-failed' => 'Tidak bisa terhubung. Coba lagi.',
        'too-many-requests' => 'Terlalu banyak percobaan. Coba lagi nanti.',
        'operation-not-allowed' => 'Login email belum diaktifkan di Firebase.',
        'user-disabled' => 'Akun ini tidak aktif.',
        _ => 'Permintaan tidak berhasil. Coba lagi.',
      });
    }
  }
}
