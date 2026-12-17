import 'package:flutter_test/flutter_test.dart';
import 'package:webcast_pro/services/browser_navigation_policy.dart';

void main() {
  group('BrowserNavigationPolicy.normalizeAddress', () {
    test('keeps a valid HTTPS URL', () {
      expect(BrowserNavigationPolicy.normalizeAddress('https://example.com')?.toString(), 'https://example.com');
    });
    test('adds HTTPS to a hostname', () {
      expect(BrowserNavigationPolicy.normalizeAddress('example.com')?.toString(), 'https://example.com');
    });
    test('converts search text into a Google search URL', () {
      final uri = BrowserNavigationPolicy.normalizeAddress('filmes online');
      expect(uri?.host, 'www.google.com');
      expect(uri?.queryParameters['q'], 'filmes online');
    });
    test('rejects an empty or unsupported scheme', () {
      expect(BrowserNavigationPolicy.normalizeAddress('  '), isNull);
      expect(BrowserNavigationPolicy.normalizeAddress('file:///etc/passwd'), isNull);
    });
  });

  group('BrowserNavigationPolicy.isBlockedAdUrl', () {
    test('blocks a known pop-up advertising host', () {
      expect(BrowserNavigationPolicy.isBlockedAdUrl('https://popads.net/ad'), isTrue);
    });
    test('blocks subdomains of an advertising host', () {
      expect(BrowserNavigationPolicy.isBlockedAdUrl('https://x.doubleclick.net/a'), isTrue);
    });
    test('does not block ordinary sites or invalid URLs', () {
      expect(BrowserNavigationPolicy.isBlockedAdUrl('https://youtube.com/watch?v=1'), isFalse);
      expect(BrowserNavigationPolicy.isBlockedAdUrl('not a url'), isFalse);
    });
  });
}
