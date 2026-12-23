import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// Tells the gateway an event was saved so it can push to the other person.
/// Best effort: the event is already stored and appears in their list anyway.
class PushEventClient {
  PushEventClient(
    this._origin,
    this._tokenFor, {
    http.Client Function()? client,
  }) : _client = client ?? http.Client.new;

  final Uri? _origin;
  final Future<String?> Function(String uid) _tokenFor;
  final http.Client Function() _client;

  Future<void> reviewed(String uid, String reportId, String attemptId) => _post(
    uid,
    {'type': 'review', 'reportId': reportId, 'attemptId': attemptId},
  );

  Future<void> invited(String uid, String recipient, String listingId) => _post(
    uid,
    {'type': 'invitation', 'uid': recipient, 'listingId': listingId},
  );

  Future<void> _post(String uid, Map<String, String> event) async {
    final origin = _origin;
    if (origin == null) return;
    final client = _client();
    try {
      await (() async {
        final token = await _tokenFor(uid);
        if (token == null || token.isEmpty) return;
        final response = await client.post(
          origin.replace(
            pathSegments: [
              ...origin.pathSegments.where((segment) => segment.isNotEmpty),
              'v1',
              'notify',
            ],
          ),
          headers: {
            'Authorization': 'Bearer $token',
            'Content-Type': 'application/json',
          },
          body: jsonEncode(event),
        );
        if (response.statusCode != 204) {
          debugPrint('Push event not sent: ${response.statusCode}');
        }
      })().timeout(const Duration(seconds: 20));
    } catch (error) {
      debugPrint('Push event not sent: ${error.runtimeType}');
    } finally {
      client.close();
    }
  }
}
