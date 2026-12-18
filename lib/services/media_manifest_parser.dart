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
class MediaManifestParser {
  const MediaManifestParser();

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
      final uri = _resolve(manifestUri, lines[next]);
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
          // Without an explicit BaseURL at any inheritance level, the MPD
          // itself is not a playable representation. SegmentTemplate,
          // SegmentList and SegmentBase need a DASH-capable receiver.
          final hasInheritedBase = rootBaseText != null ||
              periodBaseText != null ||
              adaptationBaseText != null;
          if (representationBaseText == null && !hasInheritedBase) continue;
          final uri = representationBaseText == null
              ? adaptationBase
              : _resolve(adaptationBase, representationBaseText);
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
