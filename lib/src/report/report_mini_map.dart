import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../ui/base_map.dart';
import 'report.dart';
import 'report_location_map.dart';

/// Still map of one report. Empty when the point cannot be drawn.
class ReportMiniMap extends StatelessWidget {
  const ReportMiniMap(this.location, {super.key});

  final ReportLocation location;

  @override
  Widget build(BuildContext context) {
    if (!location.latitude.isFinite || !location.longitude.isFinite) {
      return const SizedBox.shrink();
    }
    final point = LatLng(location.latitude, location.longitude);
    if (!isReportPointPlottable(point)) return const SizedBox.shrink();
    final colors = Theme.of(context).colorScheme;
    return SizedBox(
      height: 130,
      child: Stack(
        fit: StackFit.expand,
        children: [
          IgnorePointer(
            child: ExcludeFocus(
              child: FlutterMap(
                key: ValueKey(point),
                options: MapOptions(
                  initialCenter: point,
                  initialZoom: 15,
                  backgroundColor: colors.surfaceContainerHigh,
                  interactionOptions: const InteractionOptions(
                    flags: InteractiveFlag.none,
                    keyboardOptions: KeyboardOptions.disabled(),
                  ),
                ),
                children: const [BaseMapTiles()],
              ),
            ),
          ),
          // The point is always the centre, so no marker layer is needed.
          Center(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 32),
              child: Icon(
                Icons.location_on,
                size: 36,
                color: colors.primary,
                semanticLabel: 'Titik laporan',
              ),
            ),
          ),
          const MapAttribution(),
        ],
      ),
    );
  }
}
