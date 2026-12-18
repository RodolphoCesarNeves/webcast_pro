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

  /// Returns the normalized host boundary for a site. The browser deliberately
  /// uses the exact host plus its subdomains instead of guessing public suffixes.
  static String siteBoundary(String host) {
    final normalized = host.toLowerCase().replaceFirst(RegExp(r'^www\.'), '');
    return normalized;
  }

  static bool isGoogleDomain(String host) {
    final normalized = host.toLowerCase().replaceFirst(RegExp(r'\\.
    if (siteHost == null || siteHost.isEmpty) return true;
    final host = Uri.tryParse(rawUrl)?.host.toLowerCase() ?? '';
    if (host.isEmpty) return false;
    final boundary = siteBoundary(siteHost);
    return host == boundary || host == 'www.$boundary' || host.endsWith('.$boundary');
  }

  static bool isBlockedAdUrl(String rawUrl) {
    final host = Uri.tryParse(rawUrl)?.host.toLowerCase() ?? '';
    if (host.isEmpty) return false;
    return blockedAdDomains.any((domain) =>
        host == domain || host.endsWith('.$domain'));
  }
}
), '');
    return normalized == 'google.com' || normalized.endsWith('.google.com') || normalized == 'google.com.br' || normalized.endsWith('.google.com.br') || normalized == 'googleapis.com' || normalized.endsWith('.googleapis.com');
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
    return blockedAdDomains.any((domain) =>
        host == domain || host.endsWith('.$domain'));
  }
}
