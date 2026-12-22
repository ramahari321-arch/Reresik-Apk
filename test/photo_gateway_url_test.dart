import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:http/http.dart' as http;
import 'package:reresik/src/report/report_photo_client.dart';
import 'package:reresik/src/auth/auth_bootstrap.dart';

void main() {
  test('accepts HTTPS gateway path but rejects unsafe URL', () {
    expect(
      photoGatewayUrl('https://example.supabase.co/functions/v1/photo')?.path,
      '/functions/v1/photo',
    );
    for (final value in [
      '',
      'http://example.supabase.co/functions/v1/photo',
      'https://user@example.supabase.co/functions/v1/photo',
      'https://example.supabase.co/functions/v1/photo?token=secret',
      'https://example.supabase.co/functions/v1/photo#fragment',
    ]) {
      expect(photoGatewayUrl(value), isNull, reason: value);
    }
  });

  test('keeps Edge Function prefix when reading a photo', () async {
    Uri? requested;
    final client = ReportPhotoClient(
      Uri.parse('https://example.supabase.co/functions/v1/photo'),
      (_) async => 'token',
      client: () => MockClient((request) async {
        requested = request.url;
        return http.Response('missing', 404);
      }),
    );

    try {
      await client.read(
        uid: 'member',
        ownerUid: 'member',
        reportId: 'member_01234567890123456789',
      );
    } catch (_) {
      // URL is asserted even when the gateway reports a missing photo.
    }
    expect(
      requested.toString(),
      'https://example.supabase.co/functions/v1/photo/v1/reports/member/member_01234567890123456789/before',
    );
  });
}
