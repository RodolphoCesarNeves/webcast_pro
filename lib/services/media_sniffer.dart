import '../domain/media_item.dart';

class MediaSniffer {
  static const extensions = ['.mp4', '.m3u8', '.mpd', '.webm', '.m4v', '.mov'];

  MediaItem? parse(String rawUrl, {String? pageUrl, String? title}) {
    final uri = Uri.tryParse(rawUrl.trim());
    if (uri == null ||
        !uri.hasScheme ||
        !const ['http', 'https'].contains(uri.scheme.toLowerCase()) ||
        uri.host.isEmpty) {
      return null;
    }
    final path = uri.path.toLowerCase();
    final extension = extensions.firstWhere(
      (item) => path.endsWith(item),
      orElse: () => '',
    );
    if (extension.isEmpty) return null;

    final kind = switch (extension) {
      '.m3u8' => 'HLS',
      '.mpd' => 'DASH',
      '.webm' => 'WebM',
      _ => 'MP4',
    };
    final fallbackTitle = uri.pathSegments.isEmpty
        ? 'Vídeo detectado'
        : uri.pathSegments.last;
    return MediaItem(
      url: uri.toString(),
      kind: kind,
      title: title?.trim().isNotEmpty == true ? title!.trim() : fallbackTitle,
      pageUrl: pageUrl,
    );
  }
}
