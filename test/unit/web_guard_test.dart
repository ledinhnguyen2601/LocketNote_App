import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('W3 Vercel & PWA Manifest Configuration', () {
    test('vercel.json is valid JSON with SPA rewrite and COOP header', () {
      final file = File('vercel.json');
      expect(file.existsSync(), isTrue);

      final jsonMap = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
      final rewrites = (jsonMap['rewrites'] as List).cast<Map<String, dynamic>>();
      expect(
        rewrites.any((r) => r['source'] == '/(.*)' && r['destination'] == '/index.html'),
        isTrue,
      );

      final headers = (jsonMap['headers'] as List).cast<Map<String, dynamic>>();
      final allHeaderPairs = headers
          .expand((h) => (h['headers'] as List).cast<Map<String, dynamic>>())
          .toList();
      expect(
        allHeaderPairs.any(
          (h) =>
              h['key'] == 'Cross-Origin-Opener-Policy' &&
              h['value'] == 'same-origin-allow-popups',
        ),
        isTrue,
      );
    });

    test('web/manifest.json is valid JSON with standalone iOS/PWA fields', () {
      final file = File('web/manifest.json');
      expect(file.existsSync(), isTrue);

      final manifest = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
      expect(manifest['name'], 'Locket Note');
      expect(manifest['short_name'], 'Locket Note');
      expect(manifest['display'], 'standalone');
      expect(manifest['theme_color'], '#EAF4FF');
      expect(manifest['background_color'], '#EAF4FF');
    });

    test('web/index.html has google-signin-client_id and iOS PWA meta tags', () {
      final html = File('web/index.html').readAsStringSync();
      expect(html, contains('name="google-signin-client_id"'));
      expect(html, contains('name="apple-mobile-web-app-capable" content="yes"'));
      expect(html, contains('name="apple-mobile-web-app-status-bar-style" content="default"'));
      expect(html, contains('name="apple-mobile-web-app-title" content="Locket Note"'));
    });
  });
}

