import 'dart:async';

import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../ui/base_map.dart';
import '../onboarding/feature_guide.dart';
import '../ui/components.dart';
import 'report.dart';
import '../ui/format.dart';
import '../ui/theme.dart';
import 'waste_category_icon.dart';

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
  bool _capped = false;
  String? _selected;

  /// Page a pin tap is scrolling to; the pages passed on the way are ignored.
  int? _seeking;
  final _rail = PageController(viewportFraction: .9);
  MapController _map = MapController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _rail.dispose();
    _map.dispose();
    super.dispose();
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
          final replaced = _map;
          WidgetsBinding.instance.addPostFrameCallback(
            (_) => replaced.dispose(),
          );
          _map = MapController();
          _seeking = null;
          _selected = null;
          if (_rail.hasClients) _rail.jumpToPage(0);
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
        _capped = _next == null && page.next != null;
        _selected ??= _reports.keys.firstOrNull;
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

  /// Selects a report from its pin and brings its card forward.
  void _select(String id) {
    if (id == _selected) {
      widget.onOpenReport(id);
      return;
    }
    final page = _reports.keys.toList().indexOf(id);
    setState(() => _selected = id);
    if (!_rail.hasClients) return;
    _seeking = page;
    if (MediaQuery.disableAnimationsOf(context)) {
      _rail.jumpToPage(page);
    } else {
      unawaited(
        _rail.animateToPage(
          page,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        ),
      );
    }
  }

  void _focus(SavedReport report) {
    if (report.id == _selected) return;
    setState(() => _selected = report.id);
  }

  void _showOnMap(String? id) {
    final point = switch (_reports[id]) {
      final report? => _plotPoint(report),
      null => null,
    };
    if (point != null) _map.move(point, _map.camera.zoom);
  }

  @override
  Widget build(BuildContext context) {
    final reports = _reports.values.toList(growable: false);
    final pins = <Marker>[];
    // The newest report is drawn last; the selected one above everything.
    final ordered = [
      for (final report in reports.reversed)
        if (report.id != _selected) report,
      ?_reports[_selected],
    ];
    for (final report in ordered) {
      final point = _plotPoint(report);
      if (point == null) continue;
      void tap() => _select(report.id);
      pins.add(
        Marker(
          point: point,
          width: 190,
          height: 48,
          child: Center(
            child: Semantics(
              key: ValueKey('report-pin-${report.id}'),
              container: true,
              excludeSemantics: true,
              button: true,
              selected: report.id == _selected,
              label: '${report.category} · ${report.status}',
              onTap: tap,
              child: _Pin(
                report: report,
                selected: report.id == _selected,
                onTap: tap,
              ),
            ),
          ),
        ),
      );
    }
    final bottom = MediaQuery.paddingOf(context).bottom + 8;
    final rail = reports.isEmpty ? 0.0 : _railHeight(context) + 8;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (_initialCenter case final center?)
          KeyedSubtree(
            // A refresh starts again at the newest report.
            key: ValueKey(_viewportVersion),
            child: FlutterMap(
              key: const ValueKey('own-report-map'),
              mapController: _map,
              options: MapOptions(
                initialCenter: center,
                initialZoom: 13,
                minZoom: 3,
                maxZoom: 19,
                backgroundColor: Theme.of(context)
                    .colorScheme
                    .surfaceContainerHigh,
                interactionOptions: InteractionOptions(
                  flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
                  cursorKeyboardRotationOptions:
                      CursorKeyboardRotationOptions.disabled(),
                ),
              ),
              children: [
                const BaseMapTiles(),
                MarkerLayer(markers: pins),
                // The credit must stay visible above the cards.
                Padding(
                  padding: EdgeInsets.only(bottom: bottom + rail),
                  child: const MapAttribution(),
                ),
              ],
            ),
          )
        else if (reports.isEmpty && !_loading && _error == null)
          widget.repository == null
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.all(20),
                    child: NoticeBox(
                      'Penyimpanan laporan belum dikonfigurasi.',
                      icon: Icons.settings_outlined,
                    ),
                  ),
                )
              : const Center(
                  child: EmptyState(
                    icon: Icons.map_outlined,
                    title: 'Belum ada titik',
                    text: 'Belum ada laporan untuk ditampilkan di peta.',
                  ),
                ),
        Positioned(
          top: 8,
          left: 16,
          right: 16,
          child: _overlay(reports.length, reports.length - pins.length),
        ),
        if (reports.isNotEmpty)
          Positioned(
            left: 0,
            right: 0,
            bottom: bottom,
            height: _railHeight(context),
            child: GuideTarget('map-list', child: _buildRail(reports)),
          ),
      ],
    );
  }

  static double _railHeight(BuildContext context) =>
      MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.6) * 74 + 36;

  Widget _overlay(int count, int unplottable) {
    final palette = ReresikPalette.of(context);
    final next = _next;
    final error = _error;
    final retry = error != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Align(
                alignment: AlignmentDirectional.topStart,
                child: GuideTarget(
                  'map-view',
                  child: _Floating(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Peta laporan saya',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            '$count laporan · latar butuh internet',
                            style: TextStyle(
                              color: palette.mutedText,
                              fontSize: 12.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            if (widget.repository != null)
              _Floating(
                child: Column(
                  children: [
                    IconButton(
                      tooltip: 'Segarkan',
                      onPressed: _loading ? null : _load,
                      icon: const Icon(Icons.refresh, size: 20),
                    ),
                    if (_initialCenter != null)
                      IconButton(
                        tooltip: 'Pusatkan laporan terpilih',
                        onPressed: () => _showOnMap(_selected),
                        icon: const Icon(Icons.center_focus_strong, size: 20),
                      ),
                  ],
                ),
              ),
          ],
        ),
        if (_loading)
          const _Floating(
            child: SizedBox(
              width: 160,
              child: LinearProgressIndicator(
                semanticsLabel: 'Memuat peta laporan',
              ),
            ),
          ),
        if (error != null)
          NoticeBox(error, tone: NoticeTone.danger, margin: EdgeInsets.zero),
        if (unplottable > 0)
          NoticeBox(
            '$unplottable lokasi tidak dapat ditampilkan di peta.',
            tone: NoticeTone.warning,
            margin: EdgeInsets.zero,
          ),
        if (_capped)
          const NoticeBox(
            'Peta menampilkan laporan terbaru. Lihat riwayat lengkap di Aksi Saya.',
            margin: EdgeInsets.zero,
          ),
        if (retry || next != null)
          OutlinedButton(
            onPressed: _loading
                ? null
                : () => _load(after: retry ? _retryAfter : next),
            child: Text(retry ? 'Coba lagi' : 'Muat lebih banyak'),
          ),
      ],
    );
  }

  Widget _buildRail(List<SavedReport> reports) => PageView.builder(
    controller: _rail,
    itemCount: reports.length,
    onPageChanged: (page) {
      final report = _reports.values.elementAtOrNull(page);
      if (report == null) return;
      if (_seeking case final target?) {
        if (page == target) _seeking = null;
        return;
      }
      _focus(report);
      _showOnMap(report.id);
    },
    itemBuilder: (context, index) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: _ReportCard(
        key: ValueKey('map-report-${reports[index].id}'),
        report: reports[index],
        position: '${index + 1} dari ${reports.length}',
        plotted: _plotPoint(reports[index]) != null,
        onTap: () => widget.onOpenReport(reports[index].id),
      ),
    ),
  );
}

/// Raised surface for controls on top of the map.
class _Floating extends StatelessWidget {
  const _Floating({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Material(
    color: ReresikPalette.of(context).card,
    elevation: 3,
    shadowColor: ReresikPalette.of(context).shadow,
    borderRadius: BorderRadius.circular(16),
    clipBehavior: Clip.antiAlias,
    child: child,
  );
}

class _Pin extends StatelessWidget {
  const _Pin({
    required this.report,
    required this.selected,
    required this.onTap,
  });

  final SavedReport report;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = ReresikPalette.of(context);
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.3,
      child: Material(
        color: selected ? palette.primary : palette.card,
        elevation: 3,
        shape: StadiumBorder(side: BorderSide(color: palette.cardBorder)),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 6,
              children: [
                Container(
                  width: 11,
                  height: 11,
                  decoration: BoxDecoration(
                    color: palette.statusDot(report.status),
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 1.5),
                  ),
                ),
                Flexible(
                  child: Text(
                    report.category,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: selected ? palette.onPrimary : palette.text,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ReportCard extends StatelessWidget {
  const _ReportCard({
    super.key,
    required this.report,
    required this.position,
    required this.plotted,
    required this.onTap,
  });

  final SavedReport report;
  final String position;
  final bool plotted;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = ReresikPalette.of(context);
    final muted = TextStyle(color: palette.mutedText, fontSize: 12.5);
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.6,
      child: Semantics(
        button: true,
        child: Material(
          color: palette.card,
          elevation: 4,
          shadowColor: palette.shadow,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: palette.cardBorder),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(
                children: [
                  IconTile(wasteCategoryIcon(report.category), size: 52),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${report.status} · ${formatRelative(report.createdAt)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: muted,
                        ),
                        Text(
                          report.category,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          plotted
                              ? report.description
                              : 'Lokasi tidak dapat ditampilkan',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: muted,
                        ),
                        Text(
                          position,
                          style: muted.copyWith(
                            color: palette.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(Icons.chevron_right, color: palette.mutedText),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
