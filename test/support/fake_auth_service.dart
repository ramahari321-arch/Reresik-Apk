import 'dart:async';

import 'package:reresik/src/auth/auth_service.dart';

class FakeAuthService implements AuthService {
  FakeAuthService([this._user]);

  final _changes = StreamController<ReresikUser?>.broadcast();
  ReresikUser? _user;
  ReresikUser? _registered;
  String? _password;
  int registerCalls = 0;

  @override
  Stream<ReresikUser?> get users async* {
    yield _user;
    yield* _changes.stream;
  }

  void setUser(ReresikUser? user) {
    _user = user;
    _changes.add(user);
  }

  @override
  Future<void> register({
    required String name,
    required String email,
    required String password,
  }) async {
    registerCalls++;
    _registered = ReresikUser(uid: 'member', email: email, name: name);
    _password = password;
    setUser(_registered);
  }

  @override
  Future<void> signIn({required String email, required String password}) async {
    if (_registered?.email != email || _password != password) {
      throw const AuthFailure('Email atau kata sandi salah.');
    }
    setUser(_registered);
  }

  @override
  Future<void> signOut() async => setUser(null);

  Object? nameError;

  @override
  Future<void> updateName(String name) async {
    if (nameError case final error?) throw error;
    setUser(ReresikUser(uid: _user!.uid, email: _user!.email, name: name));
  }

  String currentPassword = 'kata-sandi-lama';
  Object? passwordError;

  @override
  Future<void> changePassword({
    required String current,
    required String next,
  }) async {
    if (passwordError case final error?) throw error;
    if (current != currentPassword) throw const WrongPasswordFailure();
    currentPassword = next;
  }

  final resets = <String>[];
  Object? resetError;

  @override
  Future<void> sendPasswordReset(String email) async {
    if (resetError case final error?) throw error;
    resets.add(email);
  }

  Future<void> dispose() => _changes.close();
}
