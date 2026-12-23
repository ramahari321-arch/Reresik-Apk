import 'package:material_ui/material_ui.dart';

import 'auth_service.dart';
import '../ui/components.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({
    super.key,
    required this.auth,
    required this.onSubmittingChanged,
  });

  final AuthService auth;
  final ValueChanged<bool> onSubmittingChanged;

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _registering = false;
  bool _busy = false;
  bool _hidePassword = true;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  void _toggleMode() {
    _formKey.currentState!.reset();
    _password.clear();
    setState(() {
      _error = null;
      _hidePassword = true;
      _registering = !_registering;
    });
  }

  Future<void> _submit() async {
    if (_busy || !_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    widget.onSubmittingChanged(true);

    try {
      final email = _email.text.trim();
      final password = _password.text;
      if (_registering) {
        await widget.auth.register(
          name: _name.text.trim(),
          email: email,
          password: password,
        );
      } else {
        await widget.auth.signIn(email: email, password: password);
      }
    } on ProfileUpdateFailure {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Akun sudah dibuat, tetapi nama belum tersimpan.'),
          ),
        );
      }
    } on AuthFailure catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Permintaan tidak berhasil. Coba lagi.');
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        widget.onSubmittingChanged(false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final heading = _registering ? 'Buat akun' : 'Masuk';

    return Scaffold(
      appBar: AppBar(
        flexibleSpace: const HeaderBackground(),
        title: const HeaderTitle(
          'Reresik',
          subtitle: 'Aksi kecilmu, perubahan besar untuk lingkungan.',
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 400),
                child: AutofillGroup(
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(heading, style: theme.textTheme.headlineMedium),
                        const SizedBox(height: 8),
                        const Text('Bersih bersama, mulai dari kita.'),
                        const SizedBox(height: 24),
                        if (_registering) ...[
                          TextFormField(
                            controller: _name,
                            enabled: !_busy,
                            autofillHints: const [AutofillHints.name],
                            textCapitalization: TextCapitalization.words,
                            textInputAction: TextInputAction.next,
                            decoration: const InputDecoration(
                              labelText: 'Nama lengkap',
                            ),
                            validator: (value) => value!.trim().isEmpty
                                ? 'Isi nama lengkap.'
                                : null,
                          ),
                          const SizedBox(height: 12),
                        ],
                        TextFormField(
                          controller: _email,
                          enabled: !_busy,
                          autofillHints: const [AutofillHints.email],
                          keyboardType: TextInputType.emailAddress,
                          textInputAction: TextInputAction.next,
                          autocorrect: false,
                          decoration: const InputDecoration(labelText: 'Email'),
                          validator: (value) =>
                              RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$')
                                  .hasMatch(value!.trim())
                              ? null
                              : 'Masukkan email yang valid.',
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _password,
                          enabled: !_busy,
                          autofillHints: [
                            _registering
                                ? AutofillHints.newPassword
                                : AutofillHints.password,
                          ],
                          obscureText: _hidePassword,
                          autocorrect: false,
                          enableSuggestions: false,
                          onFieldSubmitted: (_) => _submit(),
                          decoration: InputDecoration(
                            labelText: 'Kata sandi',
                            helperText: _registering
                                ? 'Minimal 8 karakter'
                                : null,
                            suffixIcon: IconButton(
                              tooltip: _hidePassword
                                  ? 'Tampilkan kata sandi'
                                  : 'Sembunyikan kata sandi',
                              onPressed: _busy
                                  ? null
                                  : () => setState(
                                      () => _hidePassword = !_hidePassword,
                                    ),
                              icon: Icon(
                                _hidePassword
                                    ? Icons.visibility_outlined
                                    : Icons.visibility_off_outlined,
                              ),
                            ),
                          ),
                          validator: (value) {
                            if (value == null || value.isEmpty) {
                              return 'Isi kata sandi.';
                            }
                            if (_registering && value.length < 8) {
                              return 'Gunakan minimal 8 karakter.';
                            }
                            return null;
                          },
                        ),
                        if (_error case final error?) ...[
                          const SizedBox(height: 16),
                          Semantics(
                            liveRegion: true,
                            child: Text(
                              error,
                              style: TextStyle(color: theme.colorScheme.error),
                            ),
                          ),
                        ],
                        const SizedBox(height: 24),
                        FilledButton(
                          onPressed: _busy ? null : _submit,
                          child: Text(
                            _busy
                                ? 'Memproses…'
                                : (_registering ? 'Daftar' : 'Masuk'),
                          ),
                        ),
                        TextButton(
                          onPressed: _busy ? null : _toggleMode,
                          child: Text(
                            _registering
                                ? 'Sudah punya akun? Masuk'
                                : 'Belum punya akun? Daftar',
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
