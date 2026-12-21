import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:image/image.dart' show JpegDecoder;

import 'report.dart';

Future<ui.Image> decodeReportPhoto(Uint8List bytes) async {
  const invalid = ReportFailure('Foto laporan tidak valid.');
  if (bytes.length < 4 ||
      bytes.length > reportPhotoByteLimit ||
      bytes[0] != 0xff ||
      bytes[1] != 0xd8 ||
      bytes[bytes.length - 2] != 0xff ||
      bytes.last != 0xd9) {
    throw invalid;
  }
  // Check dimensions before allocating pixels, including on web.
  final dimensions = JpegDecoder().startDecode(bytes);
  if (dimensions == null ||
      dimensions.width > reportPhotoMaxDimension ||
      dimensions.height > reportPhotoMaxDimension) {
    throw invalid;
  }
  final codec = await ui.instantiateImageCodec(bytes);
  try {
    // Keep decoded private images outside the global ImageCache.
    return (await codec.getNextFrame()).image;
  } finally {
    codec.dispose();
  }
}
