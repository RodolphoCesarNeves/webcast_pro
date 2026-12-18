import '../domain/media_item.dart';

class MediaSniffer {
  static const extensions = ['.mp4', '.m3u8', '.mpd', '.webm', '.m4v', '.mov'];

  String _extensionInUrl(String rawUrl) {
    var candidate = rawUrl.toLowerCase();
    for (var pass = 0; pass < 3; pass++) {
      for (final extension in extensions) {
        if (candidate.contains(extension)) return extension;
      }
      try {
        final decoded = Uri.decodeComponent(candidate);
        if (decoded == candidate) break;
        candidate = decoded;
      } on FormatException {
        break;
      }
    }
    return '';
  }

  MediaItem? parse(
    String rawUrl, {
    String? pageUrl,
    String? title,
    String? mimeType,
    bool allowUnknownStream = false,
  }) {
    final value = rawUrl.trim();
    final uri = Uri.tryParse(value);
    if (uri == null ||
        !uri.hasScheme ||
        !const ['http', 'https'].contains(uri.scheme.toLowerCase()) ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty) {
      return null;
    }

    // Some providers wrap the real media URL in query parameters or append
    // routing suffixes. Inspect the complete URL, including decoded layers.
    final extension = _extensionInUrl(value);
    final normalizedMime = mimeType?.split(';').first.trim().toLowerCase();
    final mimeKind = switch (normalizedMime) {
      'application/vnd.apple.mpegurl' ||
      'application/x-mpegurl' ||
      'audio/mpegurl' => 'HLS',
      'application/dash+xml' => 'DASH',
      'video/webm' => 'WebM',
      'video/mp4' || 'video/x-m4v' || 'video/quicktime' => 'MP4',
      _ => '',
    };
    final extensionKind = switch (extension) {
      '.m3u8' => 'HLS',
      '.mpd' => 'DASH',
      '.webm' => 'WebM',
      '.mp4' || '.m4v' || '.mov' => 'MP4',
      _ => '',
    };
    final kind = mimeKind.isNotEmpty ? mimeKind : extensionKind;
    if (kind.isEmpty && !allowUnknownStream) return null;
    final resolvedKind = kind.isEmpty ? 'STREAM' : kind;

    final lastSegment = uri.pathSegments.isEmpty ? '' : uri.pathSegments.last;
    String fallbackTitle = 'Vídeo detectado';
    if (lastSegment.isNotEmpty) {
      try {
        fallbackTitle = Uri.decodeComponent(lastSegment);
      } on ArgumentError {
        fallbackTitle = lastSegment;
      }
    }
    return MediaItem(
      url: uri.toString(),
      kind: resolvedKind,
      title: title?.trim().isNotEmpty == true ? title!.trim() : fallbackTitle,
      pageUrl: pageUrl,
      mimeType: normalizedMime,
    );
  }
}
