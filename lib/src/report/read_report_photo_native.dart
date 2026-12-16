import 'dart:typed_data';

import 'package:firebase_storage/firebase_storage.dart';

Future<Uint8List?> readReportPhoto(Reference photo, int maxBytes) =>
    photo.getData(maxBytes);
