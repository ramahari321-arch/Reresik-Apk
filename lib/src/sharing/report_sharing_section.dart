import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../report/work_party_action.dart';
import 'report_enrollment_section.dart';
import 'work_party_enrollment.dart';
import 'work_party_link.dart';
import 'work_party_listing.dart';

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
  bool _disposed = false;
  bool busy = false;
  bool checked = false;
  bool withdrawalPending = false;
  WorkPartyListingCandidate? candidate;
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

  Future<void> publish(DateTime scheduledAt, [WorkPartyArea? area]) async {
    if (publication != null) return;
    if (!canPublish(scheduledAt)) {
      await check(scheduledAt);
      return;
    }
    if (candidate == null && area == null) return;
    await _run(() async {
      final retrying = candidate != null;
      final attempt = candidate ??= (id: repository.newId(), area: area!);
      try {
        final result = await repository.publish(uid, reportId, attempt);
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
    final id = publication!.id;
    withdrawalPending = true;
    await repository.withdraw(uid, reportId, id);
    _accept(WorkPartyPublication(id, null));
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
  });

  final ReportSharingState state;
  final WorkPartyAction action;
  final WorkPartyEnrollmentRepository? enrollments;

  @override
  State<ReportSharingSection> createState() => _ReportSharingSectionState();
}

class _ReportSharingSectionState extends State<ReportSharingSection> {
  bool _selectingArea = false;
  bool _previewing = false;
  bool _confirmingWithdrawal = false;
  WorkPartyArea? _area;

  ReportSharingState get _state => widget.state;

  @override
  void initState() {
    super.initState();
    _checkPublication();
  }

  Future<void> _checkPublication() => _state.check(widget.action.scheduledAt);

  void _confirmPublish() {
    setState(() {
      _previewing = false;
      _selectingArea = false;
    });
    _state.publish(widget.action.scheduledAt, _area);
  }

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
      final scheduleIsUpcoming = _state.canPublish(widget.action.scheduledAt);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_state.message case final message?)
            Semantics(liveRegion: true, child: Text(message)),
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
                child: const Text('Coba bagikan ulang'),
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
              Text('Aksi terbuka dibagikan: ${listing.area.label}'),
              if (widget.enrollments case final repository?)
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
                ),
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
                  const Text(
                    'Tautan localhost hanya dapat dibuka di perangkat ini.',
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
              const Text(
                'Aksi terbuka telah ditarik dan tidak dapat dibagikan lagi.',
              ),
          ] else ...[
            if (_previewing) ...[
              Text(
                'Tinjauan aksi terbuka',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              Text(
                '${widget.action.timeZone.formatSchedule(widget.action.scheduledAt)}\n${_area!.label}',
              ),
              const Text(
                'Semua akun yang masuk dapat melihat jadwal dan wilayah ini di Beranda '
                'atau lewat tautan tanpa kode. Detail laporan dan titik temu tetap privat.',
              ),
              FilledButton(
                onPressed: _confirmPublish,
                child: const Text('Konfirmasi bagikan'),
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
                child: const Text('Tinjau berbagi'),
              ),
              TextButton(
                onPressed: () => setState(() => _selectingArea = false),
                child: const Text('Batal'),
              ),
            ] else
              OutlinedButton(
                onPressed: () => setState(() => _selectingArea = true),
                child: const Text('Bagikan aksi'),
              ),
          ],
        ],
      );
    },
  );
}
