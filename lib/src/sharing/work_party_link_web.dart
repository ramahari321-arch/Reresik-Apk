import 'package:web/web.dart' as web;

Uri? currentUri() {
  final uri = Uri.tryParse(web.window.location.href);
  return uri?.scheme == 'https' || uri?.scheme == 'http' ? uri : null;
}

void replaceUri(Uri uri) {
  final history = web.window.history;
  history.replaceState(history.state, '', uri.toString());
}
