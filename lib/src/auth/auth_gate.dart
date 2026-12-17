import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../navigation/reresik_shell.dart';
import '../report/report.dart';
import '../sharing/work_party_enrollment.dart';
import '../sharing/work_party_listing.dart';
import 'auth_screen.dart';
import 'auth_service.dart';

class AuthGate extends StatefulWidget {
  const AuthGate({
    super.key,
    required this.auth,
    required this.reports,
    required this.listings,
    this.enrollments,
    required this.listingId,
    required this.onSelectListing,
  });

  final AuthService auth;
  final ReportServices? reports;
  final WorkPartyListingRepository? listings;
  final WorkPartyEnrollmentRepository? enrollments;
  final String? listingId;
  final ValueChanged<String?> onSelectListing;

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  late final _users = widget.auth.users;
  bool _submitting = false;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<ReresikUser?>(
      stream: _users,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Scaffold(
            body: Center(
              child: Text('Sesi gagal dimuat. Buka ulang aplikasi.'),
            ),
          );
        }
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        final user = snapshot.data;
        if (user != null && !_submitting) {
          return ReresikShell(
            key: ValueKey(user.uid),
            profile: _AccountPanel(user: user, auth: widget.auth),
            uid: user.uid,
            reports: widget.reports,
            listings: widget.listings,
            enrollments: widget.enrollments,
            listingId: widget.listingId,
            onSelectListing: widget.onSelectListing,
          );
        }
        return AuthScreen(
          auth: widget.auth,
          onSubmittingChanged: (value) => setState(() => _submitting = value),
        );
      },
    );
  }
}

class _AccountPanel extends StatefulWidget {
  const _AccountPanel({required this.user, required this.auth});

  final ReresikUser user;
  final AuthService auth;

  @override
  State<_AccountPanel> createState() => _AccountPanelState();
}

class _AccountPanelState extends State<_AccountPanel> {
  bool _busy = false;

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

  Future<void> _signOut() async {
    setState(() => _busy = true);
    try {
      await widget.auth.signOut();
    } catch (_) {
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.user.name case final name?)
          Text(name, style: Theme.of(context).textTheme.titleLarge),
        Text(widget.user.email),
        const SizedBox(height: 24),
        OutlinedButton(
          onPressed: _busy ? null : _copyAccountCode,
          child: const Text('Salin kode akun'),
        ),
        OutlinedButton(
          onPressed: _busy ? null : _signOut,
          child: const Text('Keluar'),
        ),
      ],
    );
  }
}
