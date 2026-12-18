import '../domain/media_item.dart';

class MediaSniffer {
  static const extensions = ['.mp4', '.m3u8', '.mpd', '.webm', '.m4v', '.mov'];

  MediaItem? parse(
    String rawUrl, {
    String? pageUrl,
    String? title,
    String? mimeType,
  }) {
    final uri = Uri.tryParse(rawUrl.trim());
    if (uri == null ||
        !uri.hasScheme ||
        !const ['http', 'https'].contains(uri.scheme.toLowerCase()) ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty) {
      return null;
    }

    final path = uri.path.toLowerCase();
    final extension = extensions.firstWhere(
      (item) => path.endsWith(item),
      orElse: () => '',
    );
    final normalizedMime = mimeType?.split(';').first.trim().toLowerCase();
    final kind = switch (extension) {
      '.m3u8' => 'HLS',
      '.mpd' => 'DASH',
      '.webm' => 'WebM',
      '.mp4' || '.m4v' || '.mov' => 'MP4',
      _ => switch (normalizedMime) {
          'application/vnd.apple.mpegurl' ||
          'application/x-mpegurl' ||
          'audio/mpegurl' => 'HLS',
          'application/dash+xml' => 'DASH',
          'video/webm' => 'WebM',
          'video/mp4' || 'video/x-m4v' || 'video/quicktime' => 'MP4',
          _ => '',
        },
    };
    if (kind.isEmpty) return null;

    final lastSegment = uri.pathSegments.isEmpty ? '' : uri.pathSegments.last;
    String fallbackTitle = 'Vídeo detectado';
    if (lastSegment.isNotEmpty) {
      try {
        fallbackTitle = Uri.decodeComponent(lastSegment);
      } on FormatException {
        fallbackTitle = lastSegment;
      }
    }
    return MediaItem(
      url: uri.toString(),
      kind: kind,
      title: title?.trim().isNotEmpty == true ? title!.trim() : fallbackTitle,
      pageUrl: pageUrl,
      mimeType: normalizedMime,
    );
  }
}
