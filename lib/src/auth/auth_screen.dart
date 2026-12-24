import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:material_ui/material_ui.dart';

import '../ui/components.dart';
import '../ui/theme.dart';
import 'auth_service.dart';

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
  final _repeat = TextEditingController();
  bool _registering = false;
  bool _busy = false;
  bool _hidePassword = true;
  String? _error;
  bool _resetSent = false;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    _repeat.dispose();
    super.dispose();
  }

  void _toggleMode() {
    _formKey.currentState!.reset();
    _password.clear();
    _repeat.clear();
    setState(() {
      _error = null;
      _resetSent = false;
      _hidePassword = true;
      _registering = !_registering;
    });
  }

  Future<void> _forgotPassword() async {
    final sent = await showDialog<bool>(
      context: context,
      builder: (_) =>
          _ResetDialog(auth: widget.auth, email: _email.text.trim()),
    );
    if (sent != true || !mounted) return;
    setState(() {
      _error = null;
      _resetSent = true;
    });
  }

  Future<void> _submit() async {
    if (_busy || !_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
      _resetSent = false;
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
    final palette = ReresikPalette.of(context);
    return AnnotatedRegion(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: palette.card,
        body: ListView(
          padding: EdgeInsets.zero,
          children: [
            const _Hero(),
            // Rounded sheet that overlaps the photo.
            Transform.translate(
              offset: const Offset(0, -24),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: palette.card,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(28),
                  ),
                ),
                child: SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(24, 28, 24, 0),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 400),
                        child: _form(palette),
                      ),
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

  Widget _form(ReresikPalette palette) => AutofillGroup(
    child: Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              _registering ? 'Buat akun' : 'Masuk',
              style: TextStyle(
                color: palette.text,
                fontSize: 24,
                fontWeight: FontWeight.w700,
                letterSpacing: -.5,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Bersih bersama, mulai dari kita.',
            style: TextStyle(color: palette.mutedText, fontSize: 14.5),
          ),
          const SizedBox(height: 24),
          if (_registering) ...[
            _LabeledField(
              label: 'Nama lengkap',
              hint: 'Nama lengkapmu',
              controller: _name,
              enabled: !_busy,
              autofillHints: const [AutofillHints.name],
              capitalization: TextCapitalization.words,
              validator: (value) =>
                  value!.trim().isEmpty ? 'Isi nama lengkap.' : null,
            ),
            const SizedBox(height: 16),
          ],
          _LabeledField(
            label: 'Email',
            hint: 'nama@email.com',
            controller: _email,
            enabled: !_busy,
            autofillHints: const [AutofillHints.email],
            keyboardType: TextInputType.emailAddress,
            validator: _emailError,
          ),
          const SizedBox(height: 16),
          _LabeledField(
            label: 'Kata sandi',
            hint: _registering ? 'Minimal 8 karakter' : 'Masukkan kata sandi',
            controller: _password,
            enabled: !_busy,
            autofillHints: [
              _registering ? AutofillHints.newPassword : AutofillHints.password,
            ],
            obscure: _hidePassword,
            onSubmitted: _registering ? null : _submit,
            trailing: IconButton(
              tooltip: _hidePassword
                  ? 'Tampilkan kata sandi'
                  : 'Sembunyikan kata sandi',
              onPressed: _busy
                  ? null
                  : () => setState(() => _hidePassword = !_hidePassword),
              icon: Icon(
                _hidePassword
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
                size: 20,
              ),
            ),
            validator: (value) {
              if (value == null || value.isEmpty) return 'Isi kata sandi.';
              if (_registering && value.length < minimumPasswordLength) {
                return 'Gunakan minimal $minimumPasswordLength karakter.';
              }
              return null;
            },
          ),
          if (_registering) ...[
            const SizedBox(height: 16),
            _LabeledField(
              label: 'Ulangi kata sandi',
              hint: 'Ketik sekali lagi',
              controller: _repeat,
              enabled: !_busy,
              autofillHints: const [AutofillHints.newPassword],
              obscure: _hidePassword,
              onSubmitted: _submit,
              validator: (value) =>
                  value == _password.text ? null : 'Kata sandi belum sama.',
            ),
          ] else
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TextButton(
                onPressed: _busy ? null : _forgotPassword,
                child: const Text('Lupa kata sandi?'),
              ),
            ),
          if (_resetSent)
            const NoticeBox(
              'Kalau email itu terdaftar, tautan reset sudah dikirim. '
              'Cek juga folder Spam.',
              tone: NoticeTone.success,
            ),
          if (_error case final error?) ...[
            const SizedBox(height: 16),
            Semantics(
              liveRegion: true,
              child: Text(
                error,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          ],
          SizedBox(height: _registering ? 24 : 8),
          FilledButton(
            style: largeButtonStyle,
            onPressed: _busy ? null : _submit,
            child: Text(
              _busy ? 'Memproses…' : (_registering ? 'Daftar' : 'Masuk'),
            ),
          ),
          const SizedBox(height: 12),
          TextButton(
            onPressed: _busy ? null : _toggleMode,
            child: Text.rich(
              TextSpan(
                text: _registering
                    ? 'Sudah punya akun? '
                    : 'Belum punya akun? ',
                style: TextStyle(
                  color: palette.mutedText,
                  fontWeight: FontWeight.w400,
                ),
                children: [
                  TextSpan(
                    text: _registering ? 'Masuk' : 'Daftar',
                    style: TextStyle(
                      color: palette.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

String? _emailError(String? value) =>
    RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch((value ?? '').trim())
    ? null
    : 'Masukkan email yang valid.';

/// Asks where to send the reset link. Pops `true` once it was requested.
class _ResetDialog extends StatefulWidget {
  const _ResetDialog({required this.auth, required this.email});

  final AuthService auth;
  final String email;

  @override
  State<_ResetDialog> createState() => _ResetDialogState();
}

class _ResetDialogState extends State<_ResetDialog> {
  late final _email = TextEditingController(text: widget.email);
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_busy) return;
    final invalid = _emailError(_email.text);
    setState(() {
      _error = invalid;
      _busy = invalid == null;
    });
    if (invalid != null) return;
    try {
      await widget.auth.sendPasswordReset(_email.text.trim());
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = error is AuthFailure
            ? error.message
            : 'Permintaan tidak berhasil. Coba lagi.';
      });
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Lupa kata sandi'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 16,
        children: [
          const Text('Kami kirim tautan untuk membuat kata sandi baru.'),
          TextField(
            key: const ValueKey('reset-email'),
            controller: _email,
            enabled: !_busy,
            autofocus: true,
            autocorrect: false,
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email],
            decoration: InputDecoration(
              labelText: 'Email',
              errorText: _error,
              errorMaxLines: 3,
            ),
            onSubmitted: (_) => _send(),
          ),
          if (_busy)
            const LinearProgressIndicator(semanticsLabel: 'Mengirim tautan'),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: _busy ? null : () => Navigator.of(context).pop(),
        child: const Text('Batal'),
      ),
      FilledButton(
        onPressed: _busy ? null : _send,
        child: const Text('Kirim tautan'),
      ),
    ],
  );
}

class _Hero extends StatelessWidget {
  const _Hero();

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 300 + MediaQuery.paddingOf(context).top,
    child: Stack(
      fit: StackFit.expand,
      children: [
        Image.asset(
          'assets/photos/kerja-bakti.jpg',
          fit: BoxFit.cover,
          excludeFromSemantics: true,
        ),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0x800C1A10), Color(0x330C1A10), Color(0xD90C1A10)],
            ),
          ),
        ),
        SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 44),
            child: MediaQuery.withClampedTextScaling(
              maxScaleFactor: 1.4,
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  BrandMark(),
                  Text(
                    'Aksi kecilmu, perubahan besar untuk lingkungan.',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 26,
                      height: 1.15,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -.5,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

/// Filled input with its label above, as in the design.
class _LabeledField extends StatelessWidget {
  const _LabeledField({
    required this.label,
    required this.hint,
    required this.controller,
    required this.enabled,
    required this.autofillHints,
    required this.validator,
    this.keyboardType,
    this.capitalization = TextCapitalization.none,
    this.obscure = false,
    this.onSubmitted,
    this.trailing,
  });

  final String label;
  final String hint;
  final TextEditingController controller;
  final bool enabled;
  final List<String> autofillHints;
  final FormFieldValidator<String> validator;
  final TextInputType? keyboardType;
  final TextCapitalization capitalization;
  final bool obscure;

  /// Null moves on to the next field.
  final VoidCallback? onSubmitted;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final palette = ReresikPalette.of(context);
    final labelHeight = MediaQuery.textScalerOf(context).scale(20);
    OutlineInputBorder border([Color? color]) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: color == null
          ? BorderSide.none
          : BorderSide(color: color, width: 2),
    );
    final error = Theme.of(context).colorScheme.error;
    return Stack(
      children: [
        // One node, so a screen reader names the input by its label.
        MergeSemantics(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: labelHeight,
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: palette.text,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              TextFormField(
                key: ValueKey('auth-$label'),
                controller: controller,
                enabled: enabled,
                autofillHints: autofillHints,
                keyboardType: keyboardType,
                textCapitalization: capitalization,
                textInputAction: onSubmitted == null
                    ? TextInputAction.next
                    : TextInputAction.done,
                obscureText: obscure,
                autocorrect: false,
                enableSuggestions: trailing == null,
                onFieldSubmitted: (_) => onSubmitted?.call(),
                style: const TextStyle(fontSize: 15.5),
                decoration: InputDecoration(
                  hintText: hint,
                  hintStyle: TextStyle(color: palette.mutedText),
                  fillColor: palette.field,
                  contentPadding: EdgeInsets.fromLTRB(
                    16,
                    14,
                    trailing == null ? 16 : 52,
                    14,
                  ),
                  border: border(),
                  enabledBorder: border(),
                  disabledBorder: border(),
                  focusedBorder: border(palette.primary),
                  errorBorder: border(error),
                  focusedErrorBorder: border(error),
                ),
                validator: validator,
              ),
            ],
          ),
        ),
        if (trailing case final trailing?)
          Positioned(top: labelHeight + 6, right: 2, child: trailing),
      ],
    );
  }
}
