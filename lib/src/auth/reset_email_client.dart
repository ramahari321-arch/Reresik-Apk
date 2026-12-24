import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// Asks the gateway for the Reresik password reset email.
class ResetEmailClient {
  ResetEmailClient(this._origin, {http.Client Function()? client})
    : _client = client ?? http.Client.new;

  final Uri? _origin;
  final http.Client Function() _client;

  /// False when the gateway did not send it, so Firebase should instead.
  Future<bool> send(String email) async {
    final origin = _origin;
    if (origin == null) return false;
    final client = _client();
    try {
      final response = await client
          .post(
            origin.replace(
              pathSegments: [
                ...origin.pathSegments.where((segment) => segment.isNotEmpty),
                'v1',
                'password-reset',
              ],
            ),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'email': email}),
          )
          .timeout(const Duration(seconds: 20));
      if (response.statusCode == 204) return true;
      debugPrint('Reset email not sent: ${response.statusCode}');
    } catch (error) {
      debugPrint('Reset email not sent: ${error.runtimeType}');
    } finally {
      client.close();
    }
    return false;
  }
}
