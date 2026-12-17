import 'work_party_link_native.dart'
    if (dart.library.js_interop) 'work_party_link_web.dart'
    as platform;
import 'work_party_listing.dart';

const _listingParameter = 'kerja-bakti';

Uri? currentWorkPartyUri() => platform.currentUri();

String? workPartyListingIdFromUri(Uri uri) {
  try {
    final values = uri.queryParametersAll[_listingParameter];
    if (values == null || values.length != 1) return null;
    final id = values.single;
    return isWorkPartyListingId(id) ? id : null;
  } on FormatException {
    return null;
  }
}

Uri withWorkPartyListingId(Uri uri, String? id) {
  // Keep unrelated query values (including duplicates and encoded values).
  final parts = uri.hasQuery ? uri.query.split('&') : <String>[];
  parts.removeWhere((part) {
    try {
      return Uri.decodeQueryComponent(part.split('=').first) ==
          _listingParameter;
    } on FormatException {
      return false;
    }
  });
  if (id != null) parts.add('$_listingParameter=$id');
  if (parts.isNotEmpty) return uri.replace(query: parts.join('&'));
  if (!uri.hasQuery) return uri;
  final location = uri.removeFragment().toString().split('?').first;
  return Uri.parse(uri.hasFragment ? '$location#${uri.fragment}' : location);
}

Uri workPartyShareUri(Uri uri, String id) => uri.removeFragment().replace(
  userInfo: '',
  queryParameters: {_listingParameter: id},
);

void replaceWorkPartyLocation(String? id) {
  final uri = currentWorkPartyUri();
  if (uri != null) platform.replaceUri(withWorkPartyListingId(uri, id));
}
