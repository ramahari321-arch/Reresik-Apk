import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../report/work_party_action.dart';
import 'report_enrollment_section.dart';
import 'work_party_enrollment.dart';
import 'work_party_link.dart';
import 'work_party_listing.dart';
import 'work_party_invitation.dart';
import '../ui/components.dart';
import 'public_card.dart';
import 'public_card_editor.dart';

/// Keep unconfirmed attempts with the signed-in shell when leaving report detail.
class ReportSharingState extends ChangeNotifier {
  ReportSharingState(
    this.repository,
    this.uid,
    this.reportId, {
    this.now = DateTime.now,
  });

  final WorkPartyListingRepository repository;
  final String uid;
  final String reportId;
  final DateTime Function() now;
  WorkPartyInvitationRepository? get invitations =>
      repository is WorkPartyInvitationRepository
      ? repository as WorkPartyInvitationRepository
      : null;
  bool _disposed = false;
  bool busy = false;
  bool checked = false;
  bool withdrawalPending = false;
  WorkPartyListingCandidate? candidate;
  bool _privateCandidate = false;
  WorkPartyPublication? publication;
  String? message;

  bool canPublish(DateTime scheduledAt) => scheduledAt.isAfter(now());

  Future<void> check(DateTime scheduledAt) => _run(
    () => _checkPublication(scheduledAt),
    'Status berbagi tidak dapat dikonfirmasi.',
  );

  Future<void> _checkPublication(DateTime scheduledAt) async {
    checked = false;
    final existing = await repository.checkPublication(uid, reportId);
    if (existing != null) {
      _accept(existing);
    } else if (publication == null) {
      checked = true;
      if (!canPublish(scheduledAt)) {
        message =
            'Menurut jam perangkat, jadwal kerja bakti sudah lewat. '
            'Jika jam perangkat salah, sesuaikan lalu periksa lagi di server.';
      }
    } else {
      throw StateError('ID berbagi yang sudah dikonfirmasi tidak tersedia.');
    }
  }

  Future<void> publish(
    DateTime scheduledAt, [
    WorkPartyArea? area,
    bool invitationOnly = false,
  ]) async {
    if (publication != null) return;
    if (!canPublish(scheduledAt)) {
      await check(scheduledAt);
      return;
    }
    if (candidate == null && area == null) return;
    await _run(() async {
      final retrying = candidate != null;
      if (!retrying) _privateCandidate = invitationOnly;
      final attempt = candidate ??= (id: repository.newId(), area: area!);
      try {
        final result = await (_privateCandidate
            ? invitations!.publishPrivate(uid, reportId, attempt)
            : repository.publish(uid, reportId, attempt));
        _accept(result);
      } on WorkPartySharingRejection {
        if (!canPublish(scheduledAt)) {
          await _checkPublication(scheduledAt);
          return;
        }
        // A denial cannot settle an earlier attempt that lost its ACK.
        if (!retrying) candidate = null;
        message = 'Publikasi ditolak server. Periksa jadwal atau periksa lagi di server.';
      }
    }, 'Hasil berbagi belum dikonfirmasi server.');
  }

  Future<void> withdraw() async => _run(() async {
    final current = publication!;
    withdrawalPending = true;
    await repository.withdraw(uid, reportId, current.id);
    _accept(
      WorkPartyPublication(
        current.id,
        null,
        invitationOnly: current.invitationOnly,
      ),
    );
  }, 'Penarikan belum dikonfirmasi server.');

  void _accept(WorkPartyPublication result) {
    if (candidate case final attempt?) {
      if (attempt.id != result.id) {
        message = 'Aksi sudah dibagikan dari sesi lain.';
      }
    }
    candidate = null;
    publication = result;
    checked = true;
    if (result.listing == null) withdrawalPending = false;
  }

  Future<void> _run(Future<void> Function() operation, String failure) async {
    if (busy || _disposed) return;
    busy = true;
    message = null;
    notifyListeners();
    try {
      await operation();
    } catch (_) {
      message = failure;
    } finally {
      busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

class ReportSharingSection extends StatefulWidget {
  const ReportSharingSection({
    super.key,
    required this.state,
    required this.action,
    this.enrollments,
    this.loadPhoto,
    this.canManageSignups = true,
  });

  final ReportSharingState state;
  final WorkPartyAction action;
  final WorkPartyEnrollmentRepository? enrollments;
  final bool canManageSignups;

  /// Reads the private report photo for the optional public copy.
  final Future<Uint8List> Function()? loadPhoto;

  @override
  State<ReportSharingSection> createState() => _ReportSharingSectionState();
}

class _ReportSharingSectionState extends State<ReportSharingSection> {
  bool _selectingArea = false;
  bool _previewing = false;
  bool _confirmingWithdrawal = false;
  bool _invitationOnly = false;
  WorkPartyArea? _area;

  ReportSharingState get _state => widget.state;

  @override
  void initState() {
    super.initState();
    _checkPublication();
  }

  Future<void> _checkPublication() => _state.check(widget.action.scheduledAt);

  void _confirmPublish() {
    if (!widget.canManageSignups) return;
    setState(() {
      _previewing = false;
      _selectingArea = false;
    });
    _state.publish(widget.action.scheduledAt, _area, _invitationOnly);
  }

  void _selectArea({required bool invitationOnly}) => setState(() {
    if (_invitationOnly != invitationOnly) _area = null;
    _invitationOnly = invitationOnly;
    _selectingArea = true;
  });

  void _confirmWithdraw() {
    setState(() => _confirmingWithdrawal = false);
    _state.withdraw();
  }

  Future<void> _copy(Uri uri, String id) async {
    var message = 'Tautan disalin.';
    try {
      await Clipboard.setData(
        ClipboardData(text: workPartyShareUri(uri, id).toString()),
      );
    } catch (_) {
      message = 'Tautan tidak dapat disalin.';
    }
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _state,
    builder: (context, _) {
      final publication = _state.publication;
      final scheduleIsUpcoming =
          widget.canManageSignups &&
          _state.canPublish(widget.action.scheduledAt);
      return SectionCard(
        icon: Icons.campaign_outlined,
        title: 'Berbagi aksi',
        children: [
          if (_state.message case final message?)
            NoticeBox(message, margin: EdgeInsets.zero),
          if (_state.busy)
            const LinearProgressIndicator(
              semanticsLabel: 'Mengonfirmasi status berbagi',
            )
          else if (_state.candidate != null ||
              _state.withdrawalPending ||
              !_state.checked ||
              (publication == null && !scheduleIsUpcoming)) ...[
            if (_state.candidate != null && scheduleIsUpcoming)
              FilledButton(
                onPressed: () => _state.publish(widget.action.scheduledAt),
                child: Text(
                  _state._privateCandidate
                      ? 'Coba aktifkan ulang'
                      : 'Coba bagikan ulang',
                ),
              ),
            if (_state.withdrawalPending)
              FilledButton(
                onPressed: _state.withdraw,
                child: const Text('Coba tarik ulang'),
              ),
            OutlinedButton(
              onPressed: _checkPublication,
              child: const Text('Periksa berbagi di server'),
            ),
          ] else if (publication != null) ...[
            if (publication.listing case final listing?) ...[
              Text(
                publication.invitationOnly
                    ? 'Aksi khusus undangan: ${listing.area.label}'
                    : 'Aksi terbuka dibagikan: ${listing.area.label}',
              ),
              PublicCardEditor(
                key: ValueKey(('card', listing.id)),
                listingId: listing.id,
                kind: PublicCardKind.workParty,
                audience: publication.invitationOnly
                    ? 'akun yang diundang'
                    : 'semua akun yang masuk',
                loadPhoto: widget.loadPhoto,
              ),
              if (publication.invitationOnly &&
                  scheduleIsUpcoming &&
                  !_confirmingWithdrawal)
                _SendInvitationForm(
                  key: ValueKey(listing.id),
                  state: _state,
                  listingId: listing.id,
                ),
              if (widget.enrollments case final repository?
                  when !publication.invitationOnly ||
                      repository is WorkPartyPrivateEnrollmentRepository)
                ReportEnrollmentSection(
                  key: ValueKey((
                    _state.uid,
                    _state.reportId,
                    repository,
                    listing.id,
                  )),
                  repository: repository,
                  uid: _state.uid,
                  reportId: _state.reportId,
                  listing: listing,
                  canActivate: widget.canManageSignups,
                  privateRepository: publication.invitationOnly
                      ? repository as WorkPartyPrivateEnrollmentRepository
                      : null,
                ),
              if (!publication.invitationOnly)
                if (currentWorkPartyUri() case final uri?) ...[
                  OutlinedButton(
                    onPressed: () => _copy(uri, listing.id),
                    child: const Text('Salin tautan'),
                  ),
                  if (const [
                    'localhost',
                    '127.0.0.1',
                    '::1',
                    '0.0.0.0',
                  ].contains(uri.host))
                    Text(
                      publication.invitationOnly
                          ? 'Menarik aksi menutup undangan dan pendaftaran baru. Aksi ini tidak dapat dibuka lagi. Riwayat undangan dan jadwal peserta terdaftar tetap ada.'
                          : 'Tautan localhost hanya dapat dibuka di perangkat ini.',
                    ),
                ],
              if (_confirmingWithdrawal) ...[
                const Text(
                  'Aksi akan hilang dari daftar dan tautan. Aksi ini tidak dapat '
                  'dibagikan lagi. Informasi yang sudah disalin orang lain '
                  'tidak dapat ditarik. Menarik aksi menutup pendaftaran baru '
                  'tanpa membatalkan jadwal peserta terdaftar.',
                ),
                FilledButton(
                  onPressed: _confirmWithdraw,
                  child: const Text('Konfirmasi tarik'),
                ),
                TextButton(
                  onPressed: () =>
                      setState(() => _confirmingWithdrawal = false),
                  child: const Text('Batal'),
                ),
              ] else
                OutlinedButton(
                  onPressed: () => setState(() => _confirmingWithdrawal = true),
                  child: const Text('Tarik aksi'),
                ),
            ] else
              Text(
                publication.invitationOnly
                    ? 'Aksi khusus undangan telah ditarik dan tidak dapat dibuka lagi.'
                    : 'Aksi terbuka telah ditarik dan tidak dapat dibagikan lagi.',
              ),
          ] else if (widget.canManageSignups) ...[
            if (_previewing) ...[
              Text(
                _invitationOnly
                    ? 'Tinjauan aksi khusus undangan'
                    : 'Tinjauan aksi terbuka',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              Text(
                '${widget.action.timeZone.formatSchedule(widget.action.scheduledAt)}\n${_area!.label}',
              ),
              Text(
                _invitationOnly
                    ? 'Hanya akun yang diundang dapat melihat jadwal dan wilayah. Pendaftaran langsung dibuka untuk mereka. Mode ini tidak dapat diubah. Titik temu hanya terbuka setelah bergabung.'
                    : 'Semua akun yang masuk dapat melihat jadwal dan wilayah ini di Beranda '
                          'atau lewat tautan tanpa kode. Detail laporan dan titik temu tetap privat.',
              ),
              FilledButton(
                onPressed: _confirmPublish,
                child: Text(
                  _invitationOnly
                      ? 'Konfirmasi khusus undangan'
                      : 'Konfirmasi bagikan',
                ),
              ),
              TextButton(
                onPressed: () => setState(() => _previewing = false),
                child: const Text('Batal'),
              ),
            ] else if (_selectingArea) ...[
              DropdownButton<WorkPartyArea>(
                isExpanded: true,
                hint: const Text('Wilayah umum'),
                value: _area,
                onChanged: (area) => setState(() => _area = area),
                items: [
                  for (final area in WorkPartyArea.values)
                    DropdownMenuItem(value: area, child: Text(area.label)),
                ],
              ),
              FilledButton(
                onPressed: _area == null
                    ? null
                    : () => setState(() => _previewing = true),
                child: Text(
                  _invitationOnly ? 'Tinjau khusus undangan' : 'Tinjau berbagi',
                ),
              ),
              TextButton(
                onPressed: () => setState(() => _selectingArea = false),
                child: const Text('Batal'),
              ),
            ] else ...[
              OutlinedButton(
                onPressed: () => _selectArea(invitationOnly: false),
                child: const Text('Bagikan aksi'),
              ),
              if (_state.invitations != null)
                OutlinedButton(
                  onPressed: () => _selectArea(invitationOnly: true),
                  child: const Text('Khusus undangan'),
                ),
            ],
          ],
        ],
      );
    },
  );
}

class _SendInvitationForm extends StatefulWidget {
  const _SendInvitationForm({
    super.key,
    required this.state,
    required this.listingId,
  });

  final ReportSharingState state;
  final String listingId;

  @override
  State<_SendInvitationForm> createState() => _SendInvitationFormState();
}

class _SendInvitationFormState extends State<_SendInvitationForm> {
  final _code = TextEditingController();
  bool _busy = false;
  String? _message;

  Future<void> _send() async {
    if (_busy) return;
    final state = widget.state;
    final code = workPartyInvitationRecipient(_code.text, state.uid);
    if (code == null) {
      setState(
        () => _message = 'Masukkan kode akun Firebase relawan dari Profil, bukan kode akun sendiri.',
      );
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    var message = 'Undangan dikonfirmasi server.';
    try {
      await state.invitations!.sendInvitation(
        state.uid,
        state.reportId,
        widget.listingId,
        code,
      );
      if (mounted) _code.clear();
    } on WorkPartySharingRejection {
      message = 'Undangan ditolak server. Periksa status aksi dan jadwal.';
    } catch (_) {
      message = 'Undangan belum dikonfirmasi. Coba lagi dengan kode yang sama.';
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _message = message;
    });
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 10,
    children: [
      const Text('Minta relawan memilih Salin kode akun di Profil.'),
      TextField(
        controller: _code,
        enabled: !_busy,
        decoration: const InputDecoration(labelText: 'Kode akun relawan'),
        autocorrect: false,
      ),
      if (_busy)
        const LinearProgressIndicator(semanticsLabel: 'Mengirim undangan'),
      FilledButton(
        onPressed: _busy ? null : _send,
        child: const Text('Kirim undangan'),
      ),
      if (_message case final message?)
        NoticeBox(message, margin: EdgeInsets.zero),
    ],
  );
}
