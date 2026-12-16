import 'dart:io';

Future<void> releaseCaptureFile(String path) => File(path).delete();
