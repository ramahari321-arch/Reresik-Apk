import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../auth/auth_service.dart';
import '../notification/push_service.dart';
import '../onboarding/feature_guide.dart';
import '../onboarding/intro_setting.dart';
import '../onboarding/onboarding_screen.dart';
import '../ui/components.dart';
import '../ui/format.dart';
import '../ui/theme.dart';
import '../ui/theme_mode_setting.dart';
import 'account_summary.dart';

/// Account card, preferences and sign-out.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({
    super.key,
    required this.user,
    required this.auth,
    required this.summary,
    this.themeMode,
    this.intro,
    this.push,
    this.onOpenAdmin,
    this.onRetryAdmin,
    this.onOpened,
  });

  final ReresikUser user;
  final AuthService auth;
  final ValueListenable<AccountSummary?> summary;
  final ThemeModeSetting? themeMode;
  final IntroSetting? intro;
  final PushService? push;
  final VoidCallback? onOpenAdmin;
  final VoidCallback? onRetryAdmin;

  /// Lets the owner of the session check for a newly granted role.
  final VoidCallback? onOpened;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    widget.onOpened?.call();
  }

  Future<void> _rename() => showDialog<void>(
    context: context,
    builder: (_) => _RenameDialog(auth: widget.auth, name: widget.user.name),
  );

  Future<void> _changePassword() async {
    final changed = await showDialog<bool>(
      context: context,
      builder: (_) => _PasswordDialog(auth: widget.auth),
    );
    if (changed != true || !mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Kata sandi sudah diganti.')));
  }

  Future<void> _copyAccountCode() async {
    var message = 'Kode akun disalin.';
    try {
      await Clipboard.setData(ClipboardData(text: widget.user.uid));
    } catch (_) {
      message = 'Kode akun tidak dapat disalin.';
    }
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  Future<void> _replayIntroduction() async {
    final navigator = Navigator.of(context);
    await navigator.push(
      MaterialPageRoute<void>(
        builder: (_) => OnboardingScreen(
          uid: widget.user.uid,
          onDone: navigator.pop,
          doneLabel: 'Selesai',
        ),
      ),
    );
    await widget.intro?.resetGuides();
  }

  Future<void> _signOut() async {
    setState(() => _busy = true);
    try {
      // While still signed in: the rules only let the owner remove a device.
      await widget.push?.unregister(widget.user.uid);
      await widget.auth.signOut();
    } catch (_) {
      unawaited(widget.push?.register(widget.user.uid));
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Gagal keluar. Coba lagi.')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = ReresikPalette.of(context);
    final uid = widget.user.uid;
    return ListView(
      padding: pagePadding(context, const EdgeInsets.fromLTRB(20, 4, 20, 24)),
      children: [
        _AccountCard(user: widget.user, summary: widget.summary),
        if (widget.themeMode case final setting?) ...[
          const SizedBox(height: 12),
          GuideTarget('profil-tema', child: ThemeModePicker(setting: setting)),
          const SizedBox(height: 12),
        ],
        const SectionLabel('Akun'),
        Card(
          child: Column(
            children: [
              if (widget.push case final push?) ...[
                GuideTarget(
                  'profil-notif',
                  child: _PushSwitch(uid: uid, push: push),
                ),
                Divider(height: 1, color: palette.cardBorder),
              ],
              SettingRow(
                icon: Icons.badge_outlined,
                title: 'Ubah nama',
                onTap: _busy ? null : _rename,
              ),
              Divider(height: 1, color: palette.cardBorder),
              SettingRow(
                icon: Icons.lock_outline,
                title: 'Ganti kata sandi',
                onTap: _busy ? null : _changePassword,
              ),
              Divider(height: 1, color: palette.cardBorder),
              SettingRow(
                icon: Icons.copy_outlined,
                title: 'Salin kode akun',
                value: uid.length > 10 ? '${uid.substring(0, 8)}…' : uid,
                onTap: _busy ? null : _copyAccountCode,
              ),
              Divider(height: 1, color: palette.cardBorder),
              GuideTarget(
                'profil-panduan',
                child: SettingRow(
                  icon: Icons.explore_outlined,
                  title: 'Lihat ulang panduan',
                  onTap: _busy ? null : _replayIntroduction,
                ),
              ),
            ],
          ),
        ),
        if (widget.onOpenAdmin != null || widget.onRetryAdmin != null) ...[
          const SectionLabel('Pengelola'),
          Card(
            child: Column(
              children: [
                if (widget.onOpenAdmin case final open?)
                  SettingRow(
                    icon: Icons.verified_user_outlined,
                    title: 'Admin',
                    subtitle: 'Periksa bukti dan catat pencairan',
                    onTap: open,
                  ),
                if (widget.onRetryAdmin case final retry?)
                  SettingRow(
                    icon: Icons.refresh,
                    title: 'Coba cek akses admin',
                    onTap: retry,
                  ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 8),
        Card(
          child: SettingRow(
            icon: Icons.logout,
            title: 'Keluar',
            danger: true,
            onTap: _busy ? null : _signOut,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Reresik · Bersih bersama, mulai dari kita.',
          textAlign: TextAlign.center,
          style: TextStyle(color: palette.mutedText, fontSize: 12),
        ),
      ],
    );
  }
}

const _nameLimit = 60;

class _RenameDialog extends StatefulWidget {
  const _RenameDialog({required this.auth, required this.name});

  final AuthService auth;
  final String? name;

  @override
  State<_RenameDialog> createState() => _RenameDialogState();
}

class _RenameDialogState extends State<_RenameDialog> {
  late final _name = TextEditingController(text: widget.name);
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy) return;
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Isi nama.');
      return;
    }
    if (name == widget.name) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.auth.updateName(name);
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = error is AuthFailure
            ? error.message
            : 'Nama belum tersimpan. Coba lagi.';
      });
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Ubah nama'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: const ValueKey('new-name'),
            controller: _name,
            enabled: !_busy,
            autofocus: true,
            maxLength: _nameLimit,
            textCapitalization: TextCapitalization.words,
            decoration: InputDecoration(
              labelText: 'Nama',
              errorText: _error,
              errorMaxLines: 3,
            ),
            onSubmitted: (_) => _save(),
          ),
          if (_busy)
            const LinearProgressIndicator(semanticsLabel: 'Menyimpan nama'),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: _busy ? null : () => Navigator.of(context).pop(),
        child: const Text('Batal'),
      ),
      FilledButton(
        onPressed: _busy ? null : _save,
        child: const Text('Simpan'),
      ),
    ],
  );
}

/// Pops `true` once the password has changed.
class _PasswordDialog extends StatefulWidget {
  const _PasswordDialog({required this.auth});

  final AuthService auth;

  @override
  State<_PasswordDialog> createState() => _PasswordDialogState();
}

class _PasswordDialogState extends State<_PasswordDialog> {
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _repeat = TextEditingController();
  bool _hidden = true;
  bool _busy = false;
  String? _currentError;
  String? _nextError;
  String? _repeatError;
  String? _error;

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _repeat.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy) return;
    final current = _current.text;
    final next = _next.text;
    setState(() {
      _error = null;
      _currentError = current.isEmpty ? 'Isi kata sandi lama.' : null;
      _nextError = next.length < minimumPasswordLength
          ? 'Gunakan minimal $minimumPasswordLength karakter.'
          : next == current
          ? 'Harus berbeda dari yang lama.'
          : null;
      _repeatError = _repeat.text == next ? null : 'Kata sandi belum sama.';
      _busy =
          _currentError == null && _nextError == null && _repeatError == null;
    });
    if (!_busy) return;
    try {
      await widget.auth.changePassword(current: current, next: next);
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        switch (error) {
          case WrongPasswordFailure():
            _currentError = error.message;
          case AuthFailure():
            _error = error.message;
          default:
            _error = 'Kata sandi belum diganti. Coba lagi.';
        }
      });
    }
  }

  Widget _field(
    String key,
    String label,
    TextEditingController controller,
    String? error, {
    bool isNew = true,
    bool last = false,
  }) => TextField(
    key: ValueKey(key),
    controller: controller,
    enabled: !_busy,
    autofocus: !isNew,
    obscureText: _hidden,
    autocorrect: false,
    enableSuggestions: false,
    autofillHints: [isNew ? AutofillHints.newPassword : AutofillHints.password],
    textInputAction: last ? TextInputAction.done : TextInputAction.next,
    decoration: InputDecoration(
      labelText: label,
      errorText: error,
      errorMaxLines: 3,
    ),
    onSubmitted: last ? (_) => _save() : null,
  );

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Ganti kata sandi'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 16,
        children: [
          // Room for the floating label of the first field.
          const SizedBox.shrink(),
          _field(
            'current-password',
            'Kata sandi lama',
            _current,
            _currentError,
            isNew: false,
          ),
          _field('new-password', 'Kata sandi baru', _next, _nextError),
          _field(
            'repeat-password',
            'Ulangi kata sandi baru',
            _repeat,
            _repeatError,
            last: true,
          ),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton(
              onPressed: _busy
                  ? null
                  : () => setState(() => _hidden = !_hidden),
              child: Text(
                _hidden ? 'Tampilkan kata sandi' : 'Sembunyikan kata sandi',
              ),
            ),
          ),
          if (_error case final error?)
            Semantics(
              liveRegion: true,
              child: Text(
                error,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          if (_busy)
            const LinearProgressIndicator(
              semanticsLabel: 'Mengganti kata sandi',
            ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: _busy ? null : () => Navigator.of(context).pop(),
        child: const Text('Batal'),
      ),
      FilledButton(
        onPressed: _busy ? null : _save,
        child: const Text('Simpan'),
      ),
    ],
  );
}

class _AccountCard extends StatelessWidget {
  const _AccountCard({required this.user, required this.summary});

  final ReresikUser user;
  final ValueListenable<AccountSummary?> summary;

  @override
  Widget build(BuildContext context) {
    final palette = ReresikPalette.of(context);
    final name = user.name;
    final source = (name ?? user.email).trim();
    final initials = source
        .split(RegExp(r'\s+'))
        .take(name == null ? 1 : 2)
        .map((word) => word.characters.take(1).toString().toUpperCase())
        .join();
    return Card(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                ExcludeSemantics(
                  child: CircleAvatar(
                    radius: 32,
                    backgroundColor: palette.softGreen,
                    foregroundColor: palette.onSoftGreen,
                    child: Text(
                      initials,
                      textScaler: TextScaler.noScaling,
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (name != null)
                        Text(
                          name,
                          style: const TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      Text(
                        user.email,
                        style: TextStyle(color: palette.mutedText),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          ValueListenableBuilder(
            valueListenable: summary,
            builder: (context, value, _) => value == null
                ? const SizedBox.shrink()
                : _stats(value, palette),
          ),
        ],
      ),
    );
  }

  Widget _stats(AccountSummary summary, ReresikPalette palette) {
    String plain(Tally? tally) =>
        tally == null ? '–' : '${tally.value}${tally.more ? '+' : ''}';
    final donated = summary.donatedRupiah;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: palette.cardBorder)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          children: [
            for (final (value, label) in [
              (plain(summary.reports), 'Laporan'),
              (plain(summary.completed), 'Selesai'),
              (plain(summary.joined), 'Aksi'),
              (
                donated == null
                    ? '–'
                    : '${formatRupiahShort(donated.value)}${donated.more ? '+' : ''}',
                'Donasi',
              ),
            ])
              Expanded(
                child: MergeSemantics(
                  child: Column(
                    children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          value,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          label,
                          style: TextStyle(
                            color: palette.mutedText,
                            fontSize: 12,
                          ),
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
}

class _PushSwitch extends StatefulWidget {
  const _PushSwitch({required this.uid, required this.push});

  final String uid;
  final PushService push;

  @override
  State<_PushSwitch> createState() => _PushSwitchState();
}

class _PushSwitchState extends State<_PushSwitch> {
  bool _on = false;
  bool _busy = true;
  bool _refused = false;

  @override
  void initState() {
    super.initState();
    unawaited(_check());
  }

  Future<void> _check() async {
    var on = false;
    try {
      on = await widget.push.isAllowed();
    } catch (_) {
      // Shown as off; switching it on asks again.
    }
    if (mounted) {
      setState(() {
        _on = on;
        _busy = false;
      });
    }
  }

  Future<void> _change(bool on) async {
    setState(() {
      _busy = true;
      _refused = false;
    });
    try {
      if (!on) {
        await widget.push.disable(widget.uid);
      } else if (await widget.push.requestPermission()) {
        await widget.push.register(widget.uid);
      } else {
        _refused = true;
      }
    } catch (_) {
      _refused = on;
    }
    await _check();
  }

  @override
  Widget build(BuildContext context) => SwitchListTile(
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
    secondary: const IconTile(Icons.notifications_outlined, muted: true),
    title: const Text(
      'Notifikasi push',
      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
    ),
    subtitle: Text(
      _refused
          ? 'Belum diizinkan. Buka Setelan HP > Aplikasi > Reresik > Notifikasi.'
          : _on
          ? 'Aktif'
          : 'Nonaktif',
      style: TextStyle(
        color: ReresikPalette.of(context).mutedText,
        fontSize: 12.5,
      ),
    ),
    value: _on,
    onChanged: _busy ? null : _change,
  );
}
