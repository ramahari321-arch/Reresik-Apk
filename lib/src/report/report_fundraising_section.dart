import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../fundraising/fundraising_listing.dart';
import 'fundraising_action.dart';
import 'report.dart';
import 'work_party_action.dart';
import '../ui/format.dart';

class ReportFundraisingSection extends StatefulWidget {
  const ReportFundraisingSection({
    super.key,
    required this.report,
    required this.uid,
    required this.repository,
    required this.onReport,
    this.publications,
    this.now = DateTime.now,
  });

  final SavedReport report;
  final String uid;
  final ReportRepository repository;
  final ValueChanged<SavedReport> onReport;
  final FundraisingListingRepository? publications;
  final DateTime Function() now;

  @override
  State<ReportFundraisingSection> createState() =>
      _ReportFundraisingSectionState();
}

class _ReportFundraisingSectionState extends State<ReportFundraisingSection> {
  static final _amountPattern = RegExp(r'^[0-9]{1,10}$');

  int? _parseAmount(String value) {
    if (!_amountPattern.hasMatch(value)) return null;
    final amount = int.parse(value);
    return amount >= 1 && amount <= fundraisingAmountLimit ? amount : null;
  }

  bool _validDescription(String value) =>
      value.isNotEmpty &&
      value.length <= fundraisingDescriptionLimit &&
      utf8.encode(value).length <= fundraisingDescriptionByteLimit;
  final _form = GlobalKey<FormState>();
  final _date = TextEditingController();
  final _time = TextEditingController();
  final _target = TextEditingController();
  final _descriptions = <TextEditingController>[TextEditingController()];
  final _amounts = <TextEditingController>[TextEditingController()];
  WorkPartyTimeZone? _zone;
  FundraisingAction? _pending;
  bool _editing = false;
  bool _busy = false;
  String? _message;
  String? _listingId;
  bool _publicationChecked = false;
  bool _publicationBusy = false;
  bool _confirmingPublication = false;
  String? _publicationMessage;
  String? _publicationPendingId;

  @override
  void initState() {
    super.initState();
    if (widget.report.fundraisingAction != null &&
        widget.publications != null) {
      _checkPublication();
    }
  }

  @override
  void didUpdateWidget(ReportFundraisingSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.uid != oldWidget.uid ||
        widget.report.id != oldWidget.report.id ||
        widget.publications != oldWidget.publications) {
      _listingId = null;
      _publicationPendingId = null;
      _publicationChecked = false;
      _publicationBusy = false;
      _confirmingPublication = false;
      _publicationMessage = null;
      if (widget.report.fundraisingAction != null &&
          widget.publications != null) {
        _checkPublication();
      }
      return;
    }
    if (widget.report.fundraisingAction != null &&
        oldWidget.report.fundraisingAction == null &&
        widget.publications != null) {
      _checkPublication();
    }
  }

  Future<void> _checkPublication() async {
    final publications = widget.publications;
    if (_publicationBusy || publications == null) return;
    final uid = widget.uid;
    final reportId = widget.report.id;
    setState(() {
      _publicationBusy = true;
      _publicationMessage = null;
    });
    try {
      final listing = await publications.checkPublication(uid, reportId);
      if (!mounted ||
          widget.uid != uid ||
          widget.report.id != reportId ||
          widget.publications != publications) {
        return;
      }
      setState(() {
        _listingId = listing?.id;
        _publicationChecked = true;
        _confirmingPublication = false;
        if (listing != null) _publicationPendingId = null;
      });
    } catch (_) {
      if (mounted && widget.uid == uid && widget.report.id == reportId) {
        setState(
          () => _publicationMessage =
              'Status publikasi belum dapat dikonfirmasi.',
        );
      }
    } finally {
      if (mounted && widget.uid == uid && widget.report.id == reportId) {
        setState(() => _publicationBusy = false);
      }
    }
  }

  Future<void> _publish() async {
    final publications = widget.publications;
    if (!_confirmingPublication ||
        !_publicationChecked ||
        _publicationBusy ||
        _listingId != null ||
        publications == null) {
      return;
    }
    final id = _publicationPendingId ?? publications.newId();
    final uid = widget.uid;
    final reportId = widget.report.id;
    setState(() {
      _publicationBusy = true;
      _confirmingPublication = false;
      _publicationMessage = null;
      _publicationPendingId = id;
    });
    try {
      final result = await publications.publish(uid, reportId, id);
      if (mounted &&
          widget.uid == uid &&
          widget.report.id == reportId &&
          widget.publications == publications) {
        setState(() {
          _listingId = result.id;
          _publicationPendingId = null;
          _publicationMessage = result.id == id
              ? 'Ringkasan kampanye terbit.'
              : 'Ringkasan lain sudah terbit di server.';
        });
      }
    } catch (_) {
      if (mounted && widget.uid == uid && widget.report.id == reportId) {
        setState(
          () => _publicationMessage = 'Hasil publikasi belum pasti. Periksa status di server sebelum mencoba lagi.',
        );
      }
    } finally {
      if (mounted && widget.uid == uid && widget.report.id == reportId) {
        setState(() => _publicationBusy = false);
      }
    }
  }

  @override
  void dispose() {
    _date.dispose();
    _time.dispose();
    _target.dispose();
    for (final controller in [..._descriptions, ..._amounts]) {
      controller.dispose();
    }
    super.dispose();
  }

  void _confirmed(FundraisingResult result) {
    setState(() {
      _pending = null;
      _editing = false;
      _message = result.conflict
          ? 'Laporan sudah memiliki aksi berbeda. Aksi tersimpan ditampilkan.'
          : 'Kampanye privat tersimpan.';
    });
    widget.onReport(result.report);
  }

  Future<void> _save() async {
    if (_busy ||
        widget.report.action != null ||
        widget.report.fundraisingAction != null) {
      return;
    }
    final retry = _pending;
    FundraisingAction action;
    if (retry != null) {
      action = retry;
    } else {
      if (!_form.currentState!.validate()) return;
      final deadline = _zone!.parseSchedule(_date.text, _time.text)!;
      final items = List.generate(
        _descriptions.length,
        (index) => FundraisingCost(
          description: _descriptions[index].text,
          amountRupiah: int.parse(_amounts[index].text),
        ),
      );
      action = FundraisingAction(
        deadlineAt: deadline,
        timeZone: _zone!,
        targetRupiah: int.parse(_target.text),
        costBreakdown: items,
      );
      if (!isValidFundraisingAction(action, widget.now())) {
        setState(
          () => _message = 'Batas waktu harus setelah sekarang, maksimal 365 hari; total rincian harus sama dengan target.',
        );
        return;
      }
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final result = await widget.repository.startFundraising(
        widget.uid,
        widget.report.id,
        action,
      );
      if (mounted) _confirmed(result);
    } catch (error) {
      if (mounted) {
        setState(() {
          if (error is FundraisingRejection && retry == null) {
            _message = error.message;
          } else {
            _pending = action;
            _message = 'Kampanye belum dapat dikonfirmasi. Coba simpan ulang atau periksa server.';
          }
        });
      }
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
      final result = await widget.repository.checkFundraising(
        widget.uid,
        widget.report.id,
        pending,
      );
      if (!mounted) return;
      if (result == null) {
        setState(() => _message = 'Belum ada aksi yang dikonfirmasi server.');
      } else {
        _confirmed(result);
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _message =
              'Kampanye belum dapat dikonfirmasi. Periksa server lagi.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final action = widget.report.fundraisingAction;
    final locked = _busy || _pending != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (action != null) ...[
          if (_message != null) Text(_message!),
          Text(
            'Galang dana privat',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          Text('Simulasi: belum menerima donasi atau pembayaran.'),
          Text('Target: ${formatRupiah(action.targetRupiah)}'),
          Text(
            'Batas waktu: ${action.timeZone.formatSchedule(action.deadlineAt)}',
          ),
          for (final item in action.costBreakdown)
            Text('${item.description}: ${formatRupiah(item.amountRupiah)}'),
          if (widget.publications != null) ...[
            const SizedBox(height: 8),
            if (_publicationMessage != null)
              Semantics(liveRegion: true, child: Text(_publicationMessage!)),
            if (_publicationBusy) const LinearProgressIndicator(),
            if (_listingId != null)
              const Text('Ringkasan kampanye telah terbit untuk akun lain.'),
            if (!_publicationBusy && !_publicationChecked)
              OutlinedButton(
                onPressed: _checkPublication,
                child: const Text('Periksa publikasi di server'),
              ),
            if (_publicationChecked &&
                _listingId == null &&
                !_publicationBusy &&
                _publicationPendingId != null)
              OutlinedButton(
                onPressed: () => setState(() => _confirmingPublication = true),
                child: const Text('Coba terbitkan ulang'),
              ),
            if (_publicationChecked &&
                _listingId == null &&
                !_publicationBusy &&
                _publicationPendingId == null)
              if (_confirmingPublication) ...[
                Text(
                  'Akun lain akan melihat target ${formatRupiah(action.targetRupiah)}, batas ${action.timeZone.formatSchedule(action.deadlineAt)}, dan zona waktu. Rincian biaya, foto, dan laporan tetap privat.',
                ),
                FilledButton(
                  onPressed: _publish,
                  child: const Text('Konfirmasi terbitkan ringkasan'),
                ),
                TextButton(
                  onPressed: () =>
                      setState(() => _confirmingPublication = false),
                  child: const Text('Batal'),
                ),
              ] else
                OutlinedButton(
                  onPressed: () =>
                      setState(() => _confirmingPublication = true),
                  child: const Text('Terbitkan ringkasan kampanye'),
                ),
            if (_publicationChecked)
              OutlinedButton(
                onPressed: _publicationBusy ? null : _checkPublication,
                child: const Text('Segarkan status publikasi'),
              ),
          ],
        ] else if (widget.report.status == reportedStatus &&
            widget.report.action == null)
          if (!_editing)
            OutlinedButton(
              onPressed: () => setState(() => _editing = true),
              child: const Text('Mulai galang dana'),
            )
          else
            Form(
              key: _form,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Galang dana privat (simulasi)',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const Text(
                    'Hanya terlihat oleh akun Anda. Belum ada donasi atau pembayaran.',
                  ),
                  TextFormField(
                    controller: _target,
                    enabled: !locked,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Target rupiah',
                    ),
                    validator: (value) => _parseAmount(value ?? '') == null
                        ? 'Isi nominal bulat Rp1–Rp1.000.000.000.'
                        : null,
                  ),
                  for (
                    var index = 0;
                    index < _descriptions.length;
                    index++
                  ) ...[
                    TextFormField(
                      controller: _descriptions[index],
                      enabled: !locked,
                      decoration: InputDecoration(
                        labelText: 'Rincian biaya ${index + 1}',
                      ),
                      validator: (value) =>
                          _validDescription((value ?? '').trim())
                          ? null
                          : 'Isi rincian (1–160 karakter).',
                    ),
                    TextFormField(
                      controller: _amounts[index],
                      enabled: !locked,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: 'Nominal rincian ${index + 1} (rupiah)',
                      ),
                      validator: (value) => _parseAmount(value ?? '') == null
                          ? 'Isi nominal bulat Rp1–Rp1.000.000.000.'
                          : null,
                    ),
                  ],
                  if (_descriptions.length < 5)
                    TextButton(
                      onPressed: locked
                          ? null
                          : () => setState(() {
                              _descriptions.add(TextEditingController());
                              _amounts.add(TextEditingController());
                            }),
                      child: const Text('Tambah rincian biaya'),
                    ),
                  if (_descriptions.length > 1)
                    TextButton(
                      onPressed: locked
                          ? null
                          : () => setState(() {
                              final description = _descriptions.removeLast();
                              final amount = _amounts.removeLast();
                              description.dispose();
                              amount.dispose();
                            }),
                      child: const Text('Hapus rincian terakhir'),
                    ),
                  TextFormField(
                    controller: _date,
                    enabled: !locked,
                    decoration: const InputDecoration(
                      labelText: 'Tanggal batas waktu (DD-MM-YYYY)',
                    ),
                    validator: (value) =>
                        parseWorkPartyDate(value ?? '') == null
                        ? 'Masukkan tanggal valid (DD-MM-YYYY).'
                        : null,
                  ),
                  TextFormField(
                    controller: _time,
                    enabled: !locked,
                    decoration: const InputDecoration(
                      labelText: 'Waktu batas (HH:mm)',
                    ),
                    validator: (value) =>
                        parseWorkPartyTime(value ?? '') == null
                        ? 'Masukkan waktu valid (HH:mm).'
                        : null,
                  ),
                  DropdownButtonFormField<WorkPartyTimeZone>(
                    initialValue: _zone,
                    decoration: const InputDecoration(labelText: 'Zona waktu'),
                    items: [
                      for (final zone in WorkPartyTimeZone.values)
                        DropdownMenuItem(value: zone, child: Text(zone.label)),
                    ],
                    onChanged: locked ? null : (zone) => _zone = zone,
                    validator: (zone) =>
                        zone == null ? 'Pilih zona waktu.' : null,
                  ),
                  if (_message != null)
                    Semantics(liveRegion: true, child: Text(_message!)),
                  if (_busy) const LinearProgressIndicator(),
                  Wrap(
                    spacing: 8,
                    children: [
                      FilledButton(
                        onPressed: _busy ? null : _save,
                        child: Text(
                          _pending == null
                              ? 'Simpan kampanye privat'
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
            ),
      ],
    );
  }
}
