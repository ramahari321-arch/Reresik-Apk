import 'dart:js_interop';
import 'dart:typed_data';

import 'package:firebase_storage/firebase_storage.dart';

// FlutterFire loads these modular SDK namespaces. Use the same app and bucket
// identifier as firebase_storage_web so its emulator and retries carry over.
@JS('firebase_core.getApp')
external JSObject _getApp(JSString name);

@JS('firebase_storage.getStorage')
external JSObject _getStorage(JSObject app, JSString bucket);

@JS('firebase_storage.ref')
external JSObject _ref(JSObject storage, JSString path);

@JS('firebase_storage.getBytes')
external JSPromise<JSArrayBuffer> _getBytes(JSObject ref, JSNumber maxBytes);

Future<Uint8List?> readReportPhoto(Reference photo, int maxBytes) async {
  final storage = photo.storage;
  final jsStorage = _getStorage(
    _getApp(storage.app.name.toJS),
    storage.bucket.toJS,
  );
  final reference = _ref(jsStorage, photo.fullPath.toJS);
  // FlutterFire's web getData resolves a download URL; getBytes uses SDK auth.
  final buffer = await _getBytes(reference, maxBytes.toJS).toDart;
  return buffer.toDart.asUint8List();
}
