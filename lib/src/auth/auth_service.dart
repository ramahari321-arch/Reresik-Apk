import 'package:firebase_auth/firebase_auth.dart';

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
}

class AuthFailure implements Exception {
  const AuthFailure(this.message);

  final String message;
}

class ProfileUpdateFailure implements Exception {
  const ProfileUpdateFailure();
}

class FirebaseAuthService implements AuthService {
  FirebaseAuthService(this._auth);

  final FirebaseAuth _auth;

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
