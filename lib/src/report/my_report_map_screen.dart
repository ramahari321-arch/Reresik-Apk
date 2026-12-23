import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../ui/base_map.dart';
import '../onboarding/feature_guide.dart';
import '../ui/components.dart';
import 'report.dart';

class MyReportMapScreen extends StatefulWidget {
  const MyReportMapScreen({
    super.key,
    required this.uid,
    required this.repository,
    required this.onOpenReport,
  });

  final String uid;
  final ReportRepository? repository;
  final ValueChanged<String> onOpenReport;

  @override
  State<MyReportMapScreen> createState() => _MyReportMapScreenState();
}

class _MyReportMapScreenState extends State<MyReportMapScreen> {
  static const _maxPages = 3; // The repository returns 20 reports per page.
  static const _maxReports = 60;

  final _reports = <String, SavedReport>{};
  ReportCursor? _next;
  ReportCursor? _retryAfter;
  bool _loading = false;
  String? _error;
  int _loadedPages = 0;
  LatLng? _initialCenter;
  int _viewportVersion = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({ReportCursor? after}) async {
    final repository = widget.repository;
    if (_loading || repository == null) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await repository.listOwn(widget.uid, after: after);
      if (!mounted) return;
      setState(() {
        if (after == null) {
          _reports.clear();
          _loadedPages = 0;
          _initialCenter = null;
          _viewportVersion++;
        }
        for (final report in page.reports) {
          if (_reports.length == _maxReports) break;
          _reports.putIfAbsent(report.id, () => report);
        }
        _initialCenter ??= _reports.values.map(_plotPoint).nonNulls.firstOrNull;
        _loadedPages++;
        _next = _loadedPages < _maxPages && _reports.length < _maxReports
            ? page.next
            : null;
        _retryAfter = null;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _retryAfter = after;
        _error = switch ((after, _loadedPages)) {
          (null, 0) => 'Peta laporan tidak dapat dimuat.',
          (null, _) => 'Peta laporan tidak dapat disegarkan.',
          _ => 'Laporan berikutnya tidak dapat dimuat.',
        };
        _loading = false;
      });
    }
  }

  static LatLng? _plotPoint(SavedReport report) {
    final location = report.location;
    // Flutter Map clamps latitudes beyond Mercator's range. Skip those points
    // instead so the pin always represents the stored coordinates.
    if (location.latitude.abs() <= SphericalMercator.maxLatitude &&
        location.longitude.abs() <= 180) {
      return LatLng(location.latitude, location.longitude);
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final reports = _reports.values.toList(growable: false);
    final pins = <Marker>[];
    for (final report in reports.reversed) {
      final point = _plotPoint(report);
      if (point == null) continue;
      void open() => widget.onOpenReport(report.id);
      pins.add(
        Marker(
          point: point,
          width: 48,
          height: 48,
          child: Semantics(
            key: ValueKey('report-pin-${report.id}'),
            container: true,
            excludeSemantics: true,
            button: true,
            label: '${report.category} · ${report.status}',
            onTap: open,
            child: IconButton.filled(
              onPressed: open,
              icon: const Icon(Icons.location_on),
            ),
          ),
        ),
      );
    }
    final unplottable = reports.length - pins.length;
    final next = _next;
    final error = _error;

    return SingleChildScrollView(
      primary: false,
      padding: pagePadding(context, const EdgeInsets.fromLTRB(24, 12, 24, 16)),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                children: [
                  Text('Peta laporan saya', style: theme.textTheme.titleLarge),
                  if (widget.repository != null)
                    TextButton(
                      onPressed: _loading ? null : _load,
                      child: const Text('Segarkan'),
                    ),
                ],
              ),
              const Text(
                'Latar peta butuh internet. Pin tetap tampil saat luring.',
              ),
              const SizedBox(height: 8),
              if (widget.repository == null)
                const Text('Penyimpanan laporan belum dikonfigurasi.'),
              if (_loading)
                const LinearProgressIndicator(
                  semanticsLabel: 'Memuat peta laporan',
                ),
              if (error != null)
                Semantics(liveRegion: true, child: Text(error)),
              if (reports.isEmpty &&
                  _loadedPages > 0 &&
                  !_loading &&
                  error == null)
                const Text('Belum ada laporan untuk ditampilkan di peta.'),
              if (_initialCenter case final center?)
                SizedBox(
                  key: ValueKey(_viewportVersion),
                  height: 260,
                  child: GuideTarget(
                    'map-view',
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: FlutterMap(
                        key: const ValueKey('own-report-map'),
                        options: MapOptions(
                          initialCenter: center,
                          initialZoom: 12,
                          minZoom: 3,
                          maxZoom: 19,
                          backgroundColor:
                              theme.colorScheme.surfaceContainerHigh,
                          interactionOptions: InteractionOptions(
                            flags:
                                InteractiveFlag.all & ~InteractiveFlag.rotate,
                            cursorKeyboardRotationOptions:
                                CursorKeyboardRotationOptions.disabled(),
                          ),
                        ),
                        children: [
                          const BaseMapTiles(),
                          MarkerLayer(markers: pins),
                          const MapAttribution(),
                        ],
                      ),
                    ),
                  ),
                ),
              if (unplottable > 0)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    '$unplottable lokasi tidak dapat ditampilkan di peta.',
                  ),
                ),
              if (error != null || next != null)
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: error != null
                      ? OutlinedButton(
                          onPressed: () => _load(after: _retryAfter),
                          child: const Text('Coba lagi'),
                        )
                      : OutlinedButton(
                          onPressed: _loading ? null : () => _load(after: next),
                          child: const Text('Muat lebih banyak'),
                        ),
                ),
              if (reports.isNotEmpty)
                GuideTarget(
                  'map-list',
                  child: ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    title: const Text('Daftar laporan di peta'),
                    subtitle: const Text(
                      'Pilih laporan, termasuk pin yang bertumpuk.',
                    ),
                    children: [
                      for (final (index, report) in reports.indexed)
                        ListTile(
                          key: ValueKey('map-report-${report.id}'),
                          contentPadding: EdgeInsets.zero,
                          title: Text('${index + 1}. ${report.category}'),
                          subtitle: Text(
                            '${report.status} · ${formatReportDate(report.createdAt)}'
                            '${_plotPoint(report) == null ? '\nLokasi tidak dapat ditampilkan' : ''}',
                          ),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => widget.onOpenReport(report.id),
                        ),
                    ],
                  ),
                ),
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text('Lihat riwayat lengkap di Aksi Saya.'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
