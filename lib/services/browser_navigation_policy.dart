class BrowserNavigationPolicy {
  static const blockedAdDomains = <String>{
    'doubleclick.net',
    'googlesyndication.com',
    'googleadservices.com',
    'popads.net',
    'popcash.net',
    'propellerads.com',
    'exoclick.com',
    'adsterra.com',
    'onclicka.com',
    'trafficjunky.com',
  };

  static Uri? normalizeAddress(String input) {
    final value = input.trim();
    if (value.isEmpty) return null;
    final parsedInput = Uri.tryParse(value);
    if (parsedInput != null && parsedInput.hasScheme &&
        !const ['http', 'https'].contains(parsedInput.scheme.toLowerCase())) {
      return null;
    }
    final hasScheme = RegExp(r'^https?://', caseSensitive: false).hasMatch(value);
    final target = !hasScheme
        ? (value.contains(' ')
            ? 'https://www.google.com/search?q=${Uri.encodeQueryComponent(value)}'
            : 'https://$value')
        : value;
    final uri = Uri.tryParse(target);
    if (uri == null ||
        !const ['http', 'https'].contains(uri.scheme.toLowerCase()) ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty) {
      return null;
    }
    return uri;
  }

  /// Detects media indicators anywhere in the URL, not only at the end of
  /// the path. This covers CDN wrappers, suffixes and encoded nested URLs.
  static bool containsDirectMediaExtension(String rawUrl) {
    var candidate = rawUrl.toLowerCase();
    for (var pass = 0; pass < 3; pass++) {
      if (const ['.mp4', '.m3u8', '.mpd'].any(candidate.contains)) {
        return true;
      }
      try {
        final decoded = Uri.decodeComponent(candidate);
        if (decoded == candidate) break;
        candidate = decoded;
      } on FormatException {
        break;
      }
    }
    return false;
  }

  /// Allows cross-origin HTTPS navigation for URLs that indicate media.
  /// The original URL (including signed query parameters) is never rewritten.
  static bool isDirectMediaUrl(String rawUrl) {
    final uri = Uri.tryParse(rawUrl);
    if (uri == null ||
        uri.scheme.toLowerCase() != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty) {
      return false;
    }
    return containsDirectMediaExtension(rawUrl);
  }

  static String siteBoundary(String host) =>
      host.toLowerCase().replaceFirst(RegExp(r'^www\\.'), '');

  static bool isGoogleDomain(String host) {
    var normalized = host.toLowerCase();
    if (normalized.endsWith('.')) normalized = normalized.substring(0, normalized.length - 1);
    return normalized == 'google.com' ||
        normalized.endsWith('.google.com') ||
        normalized == 'google.com.br' ||
        normalized.endsWith('.google.com.br') ||
        normalized == 'googleapis.com' ||
        normalized.endsWith('.googleapis.com');
  }

  static bool staysWithinSite(String rawUrl, String? siteHost) {
    if (siteHost == null || siteHost.isEmpty) return true;
    final host = Uri.tryParse(rawUrl)?.host.toLowerCase() ?? '';
    if (host.isEmpty) return false;
    final boundary = siteBoundary(siteHost);
    return host == boundary || host == 'www.$boundary' || host.endsWith('.$boundary');
  }

  static bool isBlockedAdUrl(String rawUrl) {
    final host = Uri.tryParse(rawUrl)?.host.toLowerCase() ?? '';
    if (host.isEmpty) return false;
    return blockedAdDomains.any((domain) => host == domain || host.endsWith('.$domain'));
  }
}
