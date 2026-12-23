import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../ui/base_map.dart';

const reportCorrectionLimit = 100.0;
const reportCorrectionDistance = DistanceHaversine(roundResult: false);

LatLng offsetReportPoint(LatLng from, double meters, int bearing) {
  final point = reportCorrectionDistance.offset(from, meters, bearing);
  final longitude = point.longitude;
  if (longitude.abs() <= 180) return point;
  return LatLng(point.latitude, (longitude + 180) % 360 - 180);
}

bool isReportPointPlottable(LatLng point) =>
    point.latitude.abs() <= SphericalMercator.maxLatitude &&
    point.longitude.abs() <= 180;

class ReportLocationMap extends StatelessWidget {
  const ReportLocationMap({
    super.key,
    required this.anchor,
    required this.point,
    this.onMove,
  });

  final LatLng anchor;
  final LatLng point;
  final ValueChanged<LatLng>? onMove;

  static const _pinSize = 48.0;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final move = onMove;
    return SizedBox(
      key: const ValueKey('report-location-map'),
      width: double.infinity,
      height: 260,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final size = constraints.biggest;
            final center = size.center(Offset.zero);
            // Measure toward the equator so the scale also works at the
            // Mercator limit, where projecting poleward would clamp.
            final radius = math.max(
              1.0,
              size.shortestSide / 2 - _pinSize / 2 - 6,
            );
            final edge = offsetReportPoint(
              anchor,
              reportCorrectionLimit,
              anchor.latitude < 0 ? 0 : 180,
            );
            const crs = Epsg3857();
            final unitRadius =
                (crs.latLngToOffset(edge, 0).dy -
                        crs.latLngToOffset(anchor, 0).dy)
                    .abs();
            final options = MapOptions(
              initialCenter: anchor,
              initialZoom: math.log(radius / unitRadius) / math.ln2,
              crs: crs,
              backgroundColor: colors.surfaceContainerHigh,
              interactionOptions: InteractionOptions(
                flags: InteractiveFlag.none,
                keyboardOptions: const KeyboardOptions.disabled(),
                cursorKeyboardRotationOptions:
                    CursorKeyboardRotationOptions.disabled(),
              ),
            );
            final camera = MapCamera.initialCamera(options)
                .withNonRotatedSize(size);
            final projected = camera.latLngToScreenOffset(point);
            final worldWidth = camera.getWorldWidthAtZoom();
            // Keep the pin in the world copy closest to the GPS anchor.
            final pin = Offset(
              center.dx +
                  ((projected.dx - center.dx + worldWidth / 2) % worldWidth) -
                  worldWidth / 2,
              projected.dy,
            );

            return Stack(
              fit: StackFit.expand,
              children: [
                // flutter_map still registers gestures with flags disabled.
                // Only the overlaid pin should compete with form scrolling.
                IgnorePointer(
                  child: ExcludeFocus(
                    child: FlutterMap(
                      key: ValueKey((anchor, options.initialZoom)),
                      options: options,
                      children: [
                        const BaseMapTiles(),
                        CircleLayer(
                          circles: [
                            CircleMarker(
                              point: anchor,
                              radius: radius,
                              color: colors.primary.withValues(alpha: 0.08),
                              borderColor: colors.outline,
                              borderStrokeWidth: 1,
                            ),
                          ],
                        ),
                        MarkerLayer(
                          markers: [
                            Marker(
                              point: anchor,
                              width: 16,
                              height: 16,
                              child: Icon(
                                Icons.my_location,
                                size: 16,
                                color: colors.onSurface,
                                semanticLabel: 'Titik GPS asli',
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const MapAttribution(),
                PositionedDirectional(
                  top: 8,
                  end: 8,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: colors.surface.withValues(alpha: 0.88),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 6),
                      child: Text('↑ U', semanticsLabel: 'Utara di atas'),
                    ),
                  ),
                ),
                Positioned(
                  left: pin.dx - _pinSize / 2,
                  top: pin.dy - _pinSize / 2,
                  width: _pinSize,
                  height: _pinSize,
                  child: _LocationPin(
                    position: pin,
                    onDrag: move == null
                        ? null
                        : (offset) => move(
                            offset.isFinite
                                ? camera.offsetToCrs(offset)
                                : const LatLng(double.nan, double.nan),
                          ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _LocationPin extends StatelessWidget {
  const _LocationPin({required this.position, required this.onDrag});

  final Offset position;
  final ValueChanged<Offset>? onDrag;

  @override
  Widget build(BuildContext context) {
    final drag = onDrag;
    final gestureSettings = MediaQuery.maybeGestureSettingsOf(context);
    final icon = Center(
      child: Icon(
        Icons.adjust,
        size: 32,
        color: Theme.of(context).colorScheme.primary,
      ),
    );
    return Semantics(
      key: const ValueKey('report-location-pin'),
      label: drag == null ? 'Titik laporan' : 'Titik laporan, dapat digeser',
      child: drag == null
          ? icon
          : MouseRegion(
              cursor: SystemMouseCursors.grab,
              child: RawGestureDetector(
                behavior: HitTestBehavior.opaque,
                gestures: {
                  ImmediateMultiDragGestureRecognizer:
                      GestureRecognizerFactoryWithHandlers<
                        ImmediateMultiDragGestureRecognizer
                      >(ImmediateMultiDragGestureRecognizer.new, (recognizer) {
                        recognizer
                          ..gestureSettings = gestureSettings
                          ..onStart = (_) => _MovePin(position, drag);
                      }),
                },
                child: icon,
              ),
            ),
    );
  }
}

class _MovePin extends Drag {
  _MovePin(this._position, this._move);

  Offset _position;
  final ValueChanged<Offset> _move;

  @override
  void update(DragUpdateDetails details) {
    if (details.delta == Offset.zero) return;
    _position += details.delta;
    _move(_position);
  }
}
