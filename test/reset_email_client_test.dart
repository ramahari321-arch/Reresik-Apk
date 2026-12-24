import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:reresik/src/auth/reset_email_client.dart';

void main() {
  test('Email reset diminta ke gateway tanpa token', () async {
    late http.Request sent;
    final client = ResetEmailClient(
      Uri.parse('https://example.supabase.co/functions/v1/photo'),
      client: () => MockClient((request) async {
        sent = request;
        return http.Response('', 204);
      }),
    );
    expect(await client.send('a@example.test'), isTrue);
    expect(sent.method, 'POST');
    expect(sent.url.path, '/functions/v1/photo/v1/password-reset');
    expect(jsonDecode(sent.body), {'email': 'a@example.test'});
    expect(sent.headers, isNot(contains('Authorization')));
  });

  test('Kegagalan gateway menyerahkan pengiriman ke Firebase', () async {
    final origin = Uri.parse('https://example.supabase.co/functions/v1/photo');
    expect(await ResetEmailClient(null).send('a@example.test'), isFalse);
    for (final status in [400, 405, 429, 503]) {
      final client = ResetEmailClient(
        origin,
        client: () => MockClient((_) async => http.Response('', status)),
      );
      expect(await client.send('a@example.test'), isFalse, reason: '$status');
    }
    final offline = ResetEmailClient(
      origin,
      client: () => MockClient((_) async => throw http.ClientException('x')),
    );
    expect(await offline.send('a@example.test'), isFalse);
  });
}
