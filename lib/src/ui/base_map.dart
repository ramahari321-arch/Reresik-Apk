import 'package:flutter_map/flutter_map.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

const _tileUrl = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';
final _copyrightUrl = Uri.parse('https://www.openstreetmap.org/copyright');

/// OpenStreetMap street background. Must be shown with [MapAttribution].
///
/// Only the tiles in view are requested; the tile policy forbids prefetching.
class BaseMapTiles extends StatefulWidget {
  const BaseMapTiles({super.key});

  @override
  State<BaseMapTiles> createState() => _BaseMapTilesState();
}

class _BaseMapTilesState extends State<BaseMapTiles> {
  // Without a connection the pins stay usable on a plain background.
  // [TileLayer] disposes the provider.
  final _provider = NetworkTileProvider(
    silenceExceptions: true,
    cachingProvider: BuiltInMapCachingProvider.getOrCreateInstance(
      maxCacheSize: 100_000_000,
    ),
  );

  @override
  Widget build(BuildContext context) => TileLayer(
    urlTemplate: _tileUrl,
    userAgentPackageName: 'com.fpmobile.reresik',
    maxNativeZoom: 19,
    tileProvider: _provider,
    tileBuilder: Theme.of(context).brightness == Brightness.dark
        ? darkModeTileBuilder
        : null,
  );
}

/// The credit OpenStreetMap requires on every map that shows its tiles.
class MapAttribution extends StatelessWidget {
  const MapAttribution({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Align(
      alignment: Alignment.bottomRight,
      child: Semantics(
        link: true,
        child: Material(
          color: theme.colorScheme.surface.withValues(alpha: 0.88),
          child: InkWell(
            onTap: () =>
                launchUrl(_copyrightUrl, mode: LaunchMode.externalApplication),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
              child: Text(
                '© OpenStreetMap contributors',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurface,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
