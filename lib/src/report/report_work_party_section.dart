import 'package:material_ui/material_ui.dart';

import 'report.dart';
import 'work_party_action.dart';
import '../ui/components.dart';
import '../ui/theme.dart';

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
    if (action != null) {
      return SectionCard(
        icon: Icons.groups_outlined,
        title: 'Kerja bakti',
        children: [
          if (_message case final message?)
            NoticeBox(
              message,
              tone: message == _savedMessage
                  ? NoticeTone.success
                  : NoticeTone.warning,
              margin: EdgeInsets.zero,
            ),
          InfoRow(
            Icons.event_outlined,
            'Jadwal',
            action.timeZone.formatSchedule(action.scheduledAt),
          ),
          InfoRow(
            Icons.location_on_outlined,
            'Titik temu',
            action.meetingPoint,
          ),
          InfoRow(
            Icons.groups_outlined,
            'Kuota relawan',
            '${action.volunteerQuota}',
          ),
        ],
      );
    }
    if (widget.report.status != reportedStatus ||
        widget.report.fundraisingAction != null) {
      return const SizedBox.shrink();
    }
    if (!_editing) {
      return CardTile(
        icon: Icons.groups_outlined,
        title: 'Mulai kerja bakti',
        subtitle: 'Ajak warga membersihkan',
        onTap: () => setState(() => _editing = true),
      );
    }
    return Form(key: _form, child: _buildForm());
  }

  Widget _buildForm() {
    final locked = _busy || _pending != null;
    return SectionCard(
      icon: Icons.groups_outlined,
      title: 'Kerja bakti privat',
      children: [
        Text(
          'Rencana ini hanya terlihat olehmu sampai dibagikan.',
          style: TextStyle(color: ReresikPalette.of(context).mutedText),
        ),
        TextFormField(
          controller: _date,
          enabled: !locked,
          keyboardType: TextInputType.datetime,
          decoration: const InputDecoration(labelText: 'Tanggal (DD-MM-YYYY)'),
          validator: _validateDate,
        ),
        TextFormField(
          controller: _time,
          enabled: !locked,
          keyboardType: TextInputType.datetime,
          decoration: const InputDecoration(labelText: 'Waktu (HH:mm)'),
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
          validator: (zone) => zone == null ? 'Pilih zona waktu.' : null,
        ),
        TextFormField(
          controller: _meetingPoint,
          enabled: !locked,
          decoration: const InputDecoration(labelText: 'Titik temu'),
          validator: (value) => isValidWorkPartyMeetingPoint(value!.trim())
              ? null
              : 'Isi titik temu (1–160 karakter).',
        ),
        TextFormField(
          controller: _quota,
          enabled: !locked,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Kuota relawan (1–100)'),
          validator: (value) => parseWorkPartyQuota(value!) == null
              ? 'Isi kuota dengan bilangan bulat 1–100.'
              : null,
        ),
        if (_message case final message?)
          NoticeBox(message, tone: NoticeTone.warning, margin: EdgeInsets.zero),
        if (_busy)
          const LinearProgressIndicator(
            semanticsLabel: 'Memproses aksi privat',
          ),
        FilledButton(
          onPressed: _busy ? null : _save,
          child: Text(
            _pending == null ? 'Simpan aksi privat' : 'Coba simpan ulang',
          ),
        ),
        if (_pending != null)
          OutlinedButton(
            onPressed: _busy ? null : _checkServer,
            child: const Text('Periksa laporan di server'),
          )
        else
          TextButton(
            onPressed: _busy
                ? null
                : () => setState(() {
                    _editing = false;
                    _message = null;
                  }),
            child: const Text('Batal'),
          ),
      ],
    );
  }
}
