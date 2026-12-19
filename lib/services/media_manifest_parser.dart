import 'package:xml/xml.dart';

/// A playable variant advertised by an HLS master playlist or DASH MPD.
class MediaStreamVariant {
  const MediaStreamVariant({
    required this.url,
    this.bandwidth,
    this.width,
    this.height,
    this.codecs,
    this.mimeType,
  });

  final Uri url;
  final int? bandwidth;
  final int? width;
  final int? height;
  final String? codecs;
  final String? mimeType;

  String get label {
    if (height != null) return '${height}p';
    if (bandwidth != null) return '${(bandwidth! / 1000).round()} kbps';
    return mimeType ?? 'Automático';
  }
}

/// Parses public HLS/DASH metadata only. It does not fetch segments, decrypt
/// content, or bypass authentication/DRM. The manifest URL remains the
/// canonical playback candidate when no selectable variants are advertised.
class HlsMediaPlaylistInfo {
  const HlsMediaPlaylistInfo({
    required this.segmentCount,
    required this.targetDurationSeconds,
    required this.isLive,
    required this.hasEndList,
    required this.hasEncryptionKeyTag,
  });

  final int segmentCount;
  final double? targetDurationSeconds;
  final bool isLive;
  final bool hasEndList;
  /// Diagnostic only. The parser never decrypts or removes encryption.
  final bool hasEncryptionKeyTag;
}

/// Parses HLS/DASH metadata without fetching segments or bypassing access controls.
class MediaManifestParser {
  const MediaManifestParser();

  HlsMediaPlaylistInfo inspectHlsMediaPlaylist(String source) {
    final lines = source.split(RegExp(r'\\r?\\n')).map((line) => line.trim()).toList();
    final segments = lines.where((line) => line.isNotEmpty && !line.startsWith('#')).length;
    final target = lines.where((line) => line.startsWith('#EXT-X-TARGETDURATION:'))
        .map((line) => double.tryParse(line.substring('#EXT-X-TARGETDURATION:'.length).trim()))
        .whereType<double>().firstOrNull;
    final endList = lines.any((line) => line == '#EXT-X-ENDLIST');
    final encrypted = lines.any((line) => line.startsWith('#EXT-X-KEY:') &&
        !line.contains('METHOD=NONE'));
    return HlsMediaPlaylistInfo(
      segmentCount: segments,
      targetDurationSeconds: target,
      isLive: !endList,
      hasEndList: endList,
      hasEncryptionKeyTag: encrypted,
    );
  }

  List<MediaStreamVariant> parseHls(String source, Uri manifestUri) {
    final lines = source.split(RegExp(r'\r?\n')).map((line) => line.trim()).toList();
    final variants = <MediaStreamVariant>[];
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      if (!line.startsWith('#EXT-X-STREAM-INF:')) continue;
      final attributes = _parseHlsAttributes(line.substring('#EXT-X-STREAM-INF:'.length));
      var next = i + 1;
      while (next < lines.length && (lines[next].isEmpty || lines[next].startsWith('#'))) {
        next++;
      }
      if (next >= lines.length) continue;
      final uri = _resolveHls(manifestUri, lines[next]);
      if (uri == null) continue;
      final resolution = attributes['RESOLUTION']?.split('x');
      variants.add(MediaStreamVariant(
        url: uri,
        bandwidth: int.tryParse(attributes['AVERAGE-BANDWIDTH'] ?? attributes['BANDWIDTH'] ?? ''),
        width: resolution != null && resolution.length == 2 ? int.tryParse(resolution[0]) : null,
        height: resolution != null && resolution.length == 2 ? int.tryParse(resolution[1]) : null,
        codecs: attributes['CODECS'],
        mimeType: 'application/vnd.apple.mpegurl',
      ));
      i = next;
    }
    return variants;
  }

  List<MediaStreamVariant> parseDash(String source, Uri manifestUri) {
    final document = XmlDocument.parse(source);
    final root = document.rootElement;
    final rootBaseText = _childText(root, 'BaseURL');
    final rootBase = rootBaseText == null
        ? manifestUri
        : _resolve(manifestUri, rootBaseText) ?? manifestUri;
    final variants = <MediaStreamVariant>[];

    for (final period in root.children.whereType<XmlElement>().where((element) => element.name.local == 'Period')) {
      final periodBaseText = _childText(period, 'BaseURL');
      final periodBase = periodBaseText == null
          ? rootBase
          : _resolve(rootBase, periodBaseText) ?? rootBase;
      for (final adaptation in period.descendants
          .where((node) => node is XmlElement && node.name.local == 'AdaptationSet')
          .cast<XmlElement>()) {
        final adaptationMime = adaptation.getAttribute('mimeType');
        final adaptationBaseText = _childText(adaptation, 'BaseURL');
        final adaptationBase = adaptationBaseText == null
            ? periodBase
            : _resolve(periodBase, adaptationBaseText) ?? periodBase;
        for (final representation in adaptation.children
            .whereType<XmlElement>()
            .where((element) => element.name.local == 'Representation')) {
          final representationBaseText = _childText(representation, 'BaseURL');
          final usesSegmentAddressing = representation.children
                  .whereType<XmlElement>()
                  .any((element) => const {
                        'SegmentTemplate',
                        'SegmentList',
                        'SegmentBase',
                      }.contains(element.name.local)) ||
              adaptation.children.whereType<XmlElement>().any((element) =>
                  const {'SegmentTemplate', 'SegmentList', 'SegmentBase'}
                      .contains(element.name.local));
          // Segment-addressed representations are not standalone files.
          // Do not expose the MPD, a directory BaseURL, or a segment template
          // as if it were a directly playable video URL.
          if (usesSegmentAddressing || representationBaseText == null) continue;
          final uri = _resolve(adaptationBase, representationBaseText);
          if (uri == null || uri == manifestUri) continue;
          variants.add(MediaStreamVariant(
            url: uri,
            bandwidth: int.tryParse(representation.getAttribute('bandwidth') ?? ''),
            width: int.tryParse(representation.getAttribute('width') ?? ''),
            height: int.tryParse(representation.getAttribute('height') ?? ''),
            codecs: representation.getAttribute('codecs') ?? adaptation.getAttribute('codecs'),
            mimeType: representation.getAttribute('mimeType') ?? adaptationMime,
          ));
        }
      }
    }
    return variants;
  }

  Uri? _resolveHls(Uri base, String reference) {
    final resolved = _resolve(base, reference);
    if (resolved == null || resolved.hasQuery || !base.hasQuery ||
        resolved.host != base.host || resolved.scheme != base.scheme) {
      return resolved;
    }
    // Signed CDN master-playlist URLs commonly carry the access token in the
    // query string while child variant URIs are relative. Preserve that query
    // only for same-origin relative children; never leak it to another host.
    final referenceUri = Uri.tryParse(reference.trim());
    if (referenceUri == null || referenceUri.hasScheme || referenceUri.hasAuthority) {
      return resolved;
    }
    return resolved.replace(query: base.query);
  }

  Uri? _resolve(Uri base, String reference) {
    final value = reference.trim();
    if (value.isEmpty) return null;
    final referenceUri = Uri.tryParse(value);
    if (referenceUri == null) return null;
    final resolved = base.resolveUri(referenceUri);
    if (!const ['http', 'https'].contains(resolved.scheme) || resolved.host.isEmpty) return null;
    return resolved;
  }

  String? _childText(XmlElement element, String localName) {
    for (final child in element.children.whereType<XmlElement>()) {
      if (child.name.local == localName) return child.innerText.trim();
    }
    return null;
  }

  Map<String, String> _parseHlsAttributes(String input) {
    final result = <String, String>{};
    final pattern = RegExp(r'([A-Z0-9-]+)=("[^"]*"|[^,]*)');
    for (final match in pattern.allMatches(input)) {
      result[match.group(1)!] = match.group(2)!.replaceAll(RegExp(r'^"|"$'), '');
    }
    return result;
  }
}
