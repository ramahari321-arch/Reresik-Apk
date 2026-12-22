import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import 'report.dart';

class ReportPhotoAccessDenied extends ReportFailure {
  const ReportPhotoAccessDenied() : super('Akses foto laporan ditolak.');
}

class ReportPhotoConflict extends ReportFailure {
  const ReportPhotoConflict() : super('Foto untuk ID ini tidak cocok.');
}

class ReportPhotoUnavailable extends ReportFailure {
  const ReportPhotoUnavailable()
    : super('Layanan foto laporan belum dikonfigurasi.');
}

class ReportPhotoClient {
  ReportPhotoClient(
    this._origin,
    this._tokenFor, {
    http.Client Function()? client,
  }) : _client = client ?? http.Client.new;

  final Uri? _origin;
  final Future<String?> Function(String uid) _tokenFor;
  final http.Client Function() _client;
  static final _uidPattern = RegExp(r'^[a-zA-Z0-9_-]{1,128}$');
  static final _suffixPattern = RegExp(r'^[a-zA-Z0-9]{20}$');
  static const _timeout = Duration(seconds: 20);
  static const _invalid = ReportFailure('Foto laporan tidak valid.');

  bool get isConfigured => _origin != null;

  Future<Uint8List> read({
    required String uid,
    required String ownerUid,
    required String reportId,
    String? attemptId,
    bool Function()? isCurrent,
  }) => _request(uid, ownerUid, reportId, attemptId, isCurrent: isCurrent);

  Future<void> upload({
    required String uid,
    required String reportId,
    String? attemptId,
    required Uint8List bytes,
  }) async {
    if (bytes.isEmpty || bytes.length > reportPhotoByteLimit) throw _invalid;
    await _request(uid, uid, reportId, attemptId, upload: bytes);
  }

  Future<Uint8List> _request(
    String uid,
    String ownerUid,
    String reportId,
    String? attemptId, {
    Uint8List? upload,
    bool Function()? isCurrent,
  }) async {
    final origin = _origin;
    if (origin == null) throw const ReportPhotoUnavailable();
    final prefix = '${ownerUid}_';
    if (!_uidPattern.hasMatch(ownerUid) ||
        !reportId.startsWith(prefix) ||
        !_suffixPattern.hasMatch(reportId.substring(prefix.length)) ||
        (attemptId != null && !_suffixPattern.hasMatch(attemptId))) {
      throw _invalid;
    }
    void requireCurrent() {
      if (isCurrent?.call() == false) throw const ReportPhotoAccessDenied();
    }

    requireCurrent();
    final token = await _tokenFor(uid).timeout(_timeout);
    requireCurrent();
    if (token == null || token.isEmpty) throw const ReportPhotoAccessDenied();
    final uri = origin.replace(
      pathSegments: [
        ...origin.pathSegments.where((segment) => segment.isNotEmpty),
        'v1',
        'reports',
        ownerUid,
        reportId,
        if (attemptId == null) 'before' else ...['after', attemptId],
      ],
    );
    final request = http.Request(upload == null ? 'GET' : 'PUT', uri)
      ..followRedirects = false
      ..headers['Authorization'] = 'Bearer $token';
    if (upload != null) {
      request.headers['Content-Type'] = 'image/jpeg';
      request.bodyBytes = upload;
    }

    final client = _client();
    try {
      return await (() async {
        final response = await client.send(request);
        requireCurrent();
        switch (response.statusCode) {
          case 401 || 403:
            throw const ReportPhotoAccessDenied();
          case 404:
            throw const ReportFailure('Foto laporan tidak ditemukan.');
          case 409:
            if (upload != null) {
              // Only the backend's byte mismatch is a definitive conflict.
              // A concurrent report change also returns 409.
              final body = BytesBuilder(copy: false);
              await for (final chunk in response.stream) {
                if (body.length + chunk.length > 1024) break;
                body.add(chunk);
              }
              try {
                final error = jsonDecode(utf8.decode(body.takeBytes()));
                if (error is Map && error['error'] == 'Photo ID already used') {
                  throw const ReportPhotoConflict();
                }
              } on FormatException {
                // Unknown response; keep the draft available for retry.
              }
              throw const ReportFailure('Hasil unggah belum pasti. Coba lagi.');
            }
            throw _invalid;
          case 413 || 415 || 422:
            throw _invalid;
        }
        if (upload != null && response.statusCode == 204) return Uint8List(0);
        if (upload != null || response.statusCode != 200) {
          throw const ReportFailure(
            'Layanan foto belum dapat diakses. Coba lagi.',
          );
        }
        final length = response.contentLength;
        if (response.headers['content-type'] != 'image/jpeg' ||
            (length != null &&
                (length <= 0 || length > reportPhotoByteLimit))) {
          throw _invalid;
        }
        final bytes = BytesBuilder(copy: false);
        await for (final chunk in response.stream) {
          requireCurrent();
          if (bytes.length + chunk.length > reportPhotoByteLimit) {
            throw _invalid;
          }
          bytes.add(chunk);
        }
        requireCurrent();
        if (bytes.length == 0 || (length != null && bytes.length != length)) {
          throw _invalid;
        }
        return bytes.takeBytes();
      })().timeout(_timeout);
    } finally {
      client.close();
    }
  }
}
