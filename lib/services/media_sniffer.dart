import '../domain/media_item.dart';

class MediaSniffer {
  static const extensions = ['.mp4', '.m3u8', '.mpd', '.webm', '.m4v', '.mov'];

  MediaItem? parse(String rawUrl, {String? pageUrl, String? title}) {
    final uri = Uri.tryParse(rawUrl);
    if (uri == null || !uri.hasScheme || !['http', 'https'].contains(uri.scheme)) return null;
    final lower = uri.path.toLowerCase();
    final ext = extensions.firstWhere((e) => lower.endsWith(e), orElse: () => '');
    if (ext.isEmpty) return null;
    final kind = switch (ext) {
      '.m3u8' => 'HLS',
      '.mpd' => 'DASH',
      '.webm' => 'WebM',
      _ => 'MP4',
    };
    return MediaItem(url: uri.toString(), kind: kind,
        title: title?.trim().isNotEmpty == true ? title! : uri.pathSegments.isEmpty ? 'Vídeo detectado' : uri.pathSegments.last,
        pageUrl: pageUrl);
  }
}
