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
    test('rejects URLs containing embedded credentials', () {
      expect(BrowserNavigationPolicy.normalizeAddress('https://trusted.example@evil.test/video.mp4'), isNull);
      expect(BrowserNavigationPolicy.normalizeAddress('https://user:password@example.com/'), isNull);
    });
  });

  group('BrowserNavigationPolicy site boundary', () {
    test('allows the same host and its subdomains', () {
      expect(BrowserNavigationPolicy.staysWithinSite('https://futemax.academy/video', 'futemax.academy'), isTrue);
      expect(BrowserNavigationPolicy.staysWithinSite('https://cdn.futemax.academy/video.mp4', 'futemax.academy'), isTrue);
      expect(BrowserNavigationPolicy.staysWithinSite('https://www.futemax.academy/', 'www.futemax.academy'), isTrue);
    });
    test('recognizes Google domains but rejects lookalikes', () {
      expect(BrowserNavigationPolicy.isGoogleDomain('www.google.com'), isTrue);
      expect(BrowserNavigationPolicy.isGoogleDomain('google.com.br'), isTrue);
      expect(BrowserNavigationPolicy.isGoogleDomain('google.com.evil.test'), isFalse);
      expect(BrowserNavigationPolicy.isGoogleDomain('evilgoogle.com'), isFalse);
      expect(BrowserNavigationPolicy.isGoogleDomain('mail.google.com.br'), isTrue);
    });
    test('blocks unrelated and deceptive suffix domains', () {
      expect(BrowserNavigationPolicy.staysWithinSite('https://melbet-9820.pro/register', 'futemax.academy'), isFalse);
      expect(BrowserNavigationPolicy.staysWithinSite('https://futemax.academy.evil.test/', 'futemax.academy'), isFalse);
    });
    test('allows manual navigation when no site boundary is active', () {
      expect(BrowserNavigationPolicy.staysWithinSite('https://example.org/', null), isTrue);
    });
  });

  group('BrowserNavigationPolicy.isDirectMediaUrl', () {
    test('detects extension in the middle of a path', () {
      expect(BrowserNavigationPolicy.isDirectMediaUrl('https://cdn.example/video.mp4/index?token=x'), isTrue);
    });
    test('detects extension in query parameters', () {
      expect(BrowserNavigationPolicy.isDirectMediaUrl('https://cdn.example/play?file=movie.mp4&token=x'), isTrue);
    });
    test('detects encoded nested media URLs', () {
      expect(BrowserNavigationPolicy.isDirectMediaUrl('https://cdn.example/proxy?src=https%3A%2F%2Fmedia.example%2Fmovie%252Em3u8'), isTrue);
    });
    test('detects HLS and DASH extension markers when followed by suffixes', () {
      expect(BrowserNavigationPolicy.isDirectMediaUrl('https://edge.example/live.m3u8/master'), isTrue);
      expect(BrowserNavigationPolicy.isDirectMediaUrl('https://edge.example/manifest.mpd?session=x'), isTrue);
    });
    test('rejects HTTP, non-media URLs and embedded credentials', () {
      expect(BrowserNavigationPolicy.isDirectMediaUrl('http://cdn.example/movie.mp4'), isFalse);
      expect(BrowserNavigationPolicy.isDirectMediaUrl('https://cdn.example/watch?id=1'), isFalse);
      expect(BrowserNavigationPolicy.isDirectMediaUrl('https://user:pass@cdn.example/movie.mp4'), isFalse);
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
