import '../domain/media_item.dart';
import 'media_manifest_parser.dart';
import 'media_sniffer.dart';

/// Converts captured manifest responses into safe, selectable playback candidates.
/// It never expands segment templates or guesses media-segment URLs.
class MediaManifestCapture {
  final MediaManifestParser _parser = const MediaManifestParser();
  final MediaSniffer _sniffer = MediaSniffer();

  List<MediaItem> parse({
    required String kind,
    required String url,
    required String source,
    String? pageUrl,
  }) {
    final normalizedKind = kind.toUpperCase();
    if (normalizedKind != 'HLS' && normalizedKind != 'DASH') {
      return const [];
    }

    final manifestMime = normalizedKind == 'HLS'
        ? 'application/vnd.apple.mpegurl'
        : 'application/dash+xml';
    final candidates = <MediaItem>[];
    final canonical = _sniffer.parse(
      url,
      pageUrl: pageUrl,
      mimeType: manifestMime,
    );
    if (canonical != null) candidates.add(canonical);

    if (source.isEmpty || source.length > 131072) return candidates;

    try {
      final manifestUri = Uri.parse(url);
      final variants = normalizedKind == 'HLS'
          ? _parser.parseHls(source, manifestUri)
          : _parser.parseDash(source, manifestUri);

      for (final variant in variants) {
        final path = variant.url.path.toLowerCase();
        if (const ['.m4s', '.ts', '.aac', '.vtt'].any(path.endsWith)) continue;
        final item = _sniffer.parse(
          variant.url.toString(),
          pageUrl: pageUrl,
          mimeType: variant.mimeType ??
              (normalizedKind == 'HLS' ? manifestMime : null),
          title: (normalizedKind == 'HLS' ? 'HLS · ' : 'DASH · ') +
              variant.label,
        );
        if (item != null) candidates.add(item);
      }
    } catch (_) {
      // Keep the canonical manifest candidate when its body is malformed.
    }

    final unique = <String, MediaItem>{};
    for (final item in candidates) {
      unique.putIfAbsent(item.url, () => item);
    }
    return unique.values.toList(growable: false);
  }
}
