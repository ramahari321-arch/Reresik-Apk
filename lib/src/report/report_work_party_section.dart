import 'package:material_ui/material_ui.dart';

import 'report.dart';
import 'work_party_action.dart';

class ReportWorkPartySection extends StatefulWidget {
  const ReportWorkPartySection({
    super.key,
    required this.report,
    required this.uid,
    required this.repository,
    required this.onReport,
    this.now = DateTime.now,
  });

  final SavedReport report;
  final String uid;
  final ReportRepository repository;
  final ValueChanged<SavedReport> onReport;
  final DateTime Function() now;

  @override
  State<ReportWorkPartySection> createState() => _ReportWorkPartySectionState();
}

class _ReportWorkPartySectionState extends State<ReportWorkPartySection> {
  static const _uncertainMessage =
      'Aksi belum dapat dikonfirmasi. Coba simpan ulang atau periksa server.';
  static const _conflictMessage =
      'Laporan ini sudah memiliki aksi berbeda. Aksi tersimpan ditampilkan.';
  static const _savedMessage = 'Aksi privat tersimpan.';

  final _form = GlobalKey<FormState>();
  final _date = TextEditingController();
  final _time = TextEditingController();
  final _meetingPoint = TextEditingController();
  final _quota = TextEditingController();
  WorkPartyTimeZone? _timeZone;
  WorkPartyAction? _pending;
  bool _editing = false;
  bool _busy = false;
  String? _message;

  @override
  void dispose() {
    _date.dispose();
    _time.dispose();
    _meetingPoint.dispose();
    _quota.dispose();
    super.dispose();
  }

  String? _validateDate(String? _) => parseWorkPartyDate(_date.text) == null
      ? 'Masukkan tanggal yang valid (DD-MM-YYYY).'
      : null;

  String? _validateTime(String? _) => parseWorkPartyTime(_time.text) == null
      ? 'Masukkan waktu yang valid (HH:mm).'
      : null;

  Future<void> _save() async {
    if (_busy ||
        widget.report.action != null ||
        widget.report.fundraisingAction != null) {
      return;
    }
    final retry = _pending;
    WorkPartyAction action;
    if (retry != null) {
      action = retry;
    } else {
      if (!_form.currentState!.validate()) return;
      final scheduledAt = _timeZone!.parseSchedule(_date.text, _time.text)!;
      if (!isValidWorkPartySchedule(scheduledAt, widget.now())) {
        setState(() {
          _message = 'Jadwal harus setelah sekarang dan paling jauh 365 hari.';
        });
        return;
      }
      action = WorkPartyAction(
        scheduledAt: scheduledAt,
        timeZone: _timeZone!,
        meetingPoint: _meetingPoint.text,
        volunteerQuota: parseWorkPartyQuota(_quota.text)!,
      );
    }

    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final result = await widget.repository.startWorkParty(
        widget.uid,
        widget.report.id,
        action,
      );
      if (!mounted) return;
      _showConfirmed(result.report, conflict: result.conflict);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        if (error is WorkPartyRejection && retry == null) {
          _message = error.message;
        } else {
          _pending = action;
          _message = _uncertainMessage;
        }
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _checkServer() async {
    final pending = _pending;
    if (_busy || pending == null) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final result = await widget.repository.checkWorkParty(
        widget.uid,
        widget.report.id,
        pending,
      );
      if (!mounted) return;
      if (result != null) {
        _showConfirmed(result.report, conflict: result.conflict);
      } else {
        setState(() => _message = 'Belum ada aksi yang dikonfirmasi server.');
      }
    } catch (_) {
      if (mounted) setState(() => _message = _uncertainMessage);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _showConfirmed(SavedReport report, {required bool conflict}) {
    setState(() {
      _pending = null;
      _editing = false;
      _message = conflict ? _conflictMessage : _savedMessage;
    });
    widget.onReport(report);
  }

  @override
  Widget build(BuildContext context) {
    final action = widget.report.action;
    final message = _message;
    final locked = _busy || _pending != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (action != null) ...[
          if (message != null)
            Semantics(liveRegion: true, child: Text(message)),
          Text('Kerja bakti', style: Theme.of(context).textTheme.titleMedium),
          Text('Jadwal: ${action.timeZone.formatSchedule(action.scheduledAt)}'),
          Text('Titik temu: ${action.meetingPoint}'),
          Text('Kuota relawan: ${action.volunteerQuota}'),
        ] else if (widget.report.status == reportedStatus &&
            widget.report.fundraisingAction == null)
          if (_editing)
            Form(
              key: _form,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Kerja bakti privat',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const Text('Rencana ini hanya terlihat oleh akun Anda.'),
                  TextFormField(
                    controller: _date,
                    enabled: !locked,
                    decoration: const InputDecoration(
                      labelText: 'Tanggal (DD-MM-YYYY)',
                    ),
                    validator: _validateDate,
                  ),
                  TextFormField(
                    controller: _time,
                    enabled: !locked,
                    decoration: const InputDecoration(
                      labelText: 'Waktu (HH:mm)',
                    ),
                    validator: _validateTime,
                  ),
                  DropdownButtonFormField<WorkPartyTimeZone>(
                    initialValue: _timeZone,
                    decoration: const InputDecoration(labelText: 'Zona waktu'),
                    items: [
                      for (final zone in WorkPartyTimeZone.values)
                        DropdownMenuItem(value: zone, child: Text(zone.label)),
                    ],
                    onChanged: locked ? null : (zone) => _timeZone = zone,
                    validator: (zone) =>
                        zone == null ? 'Pilih zona waktu.' : null,
                  ),
                  TextFormField(
                    controller: _meetingPoint,
                    enabled: !locked,
                    decoration: const InputDecoration(labelText: 'Titik temu'),
                    validator: (value) =>
                        isValidWorkPartyMeetingPoint(value!.trim())
                        ? null
                        : 'Isi titik temu (1–160 karakter).',
                  ),
                  TextFormField(
                    controller: _quota,
                    enabled: !locked,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Kuota relawan (1–100)',
                    ),
                    validator: (value) => parseWorkPartyQuota(value!) == null
                        ? 'Isi kuota dengan bilangan bulat 1–100.'
                        : null,
                  ),
                  const SizedBox(height: 12),
                  if (message != null)
                    Semantics(liveRegion: true, child: Text(message)),
                  if (_busy)
                    const LinearProgressIndicator(
                      semanticsLabel: 'Memproses aksi privat',
                    ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton(
                        onPressed: _busy ? null : _save,
                        child: Text(
                          _pending == null
                              ? 'Simpan aksi privat'
                              : 'Coba simpan ulang',
                        ),
                      ),
                      if (_pending != null)
                        OutlinedButton(
                          onPressed: _busy ? null : _checkServer,
                          child: const Text('Periksa laporan di server'),
                        ),
                    ],
                  ),
                ],
              ),
            )
          else
            OutlinedButton(
              onPressed: () => setState(() => _editing = true),
              child: const Text('Mulai kerja bakti'),
            ),
      ],
    );
  }
}
