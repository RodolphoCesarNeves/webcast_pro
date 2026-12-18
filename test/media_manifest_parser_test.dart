import 'package:flutter_test/flutter_test.dart';
import 'package:webcast_pro/services/media_manifest_parser.dart';

void main() {
  const parser = MediaManifestParser();

  group('MediaManifestParser HLS', () {
    test('resolve master playlist variants and metadata', () {
      final variants = parser.parseHls('''
#EXTM3U
#EXT-X-STREAM-INF:BANDWIDTH=1800000,RESOLUTION=1280x720,CODECS="avc1.4d401f,mp4a.40.2"
720/index.m3u8
#EXT-X-STREAM-INF:BANDWIDTH=800000,RESOLUTION=854x480
../480/index.m3u8
''', Uri.parse('https://cdn.example/live/master.m3u8'));
      expect(variants, hasLength(2));
      expect(variants.first.url.toString(), 'https://cdn.example/live/720/index.m3u8');
      expect(variants.first.bandwidth, 1800000);
      expect(variants.first.height, 720);
      expect(variants.first.codecs, 'avc1.4d401f,mp4a.40.2');
      expect(variants.last.url.toString(), 'https://cdn.example/480/index.m3u8');
    });

    test('returns no selectable variants for a media playlist', () {
      expect(parser.parseHls('''
#EXTM3U
#EXTINF:6.0,
segment-001.ts
#EXTINF:6.0,
segment-002.ts
#EXT-X-ENDLIST
''', Uri.parse('https://cdn.example/video/index.m3u8')), isEmpty);
    });

    test('ignores malformed variant entries', () {
      expect(parser.parseHls('''
#EXTM3U
#EXT-X-STREAM-INF:BANDWIDTH=900000
# comment without URI
''', Uri.parse('https://cdn.example/master.m3u8')), isEmpty);
    });
  });

  group('MediaManifestParser DASH', () {
    test('reads representations and resolves BaseURL values', () {
      final variants = parser.parseDash('''
<MPD xmlns="urn:mpeg:dash:schema:mpd:2011">
  <BaseURL>assets/</BaseURL>
  <Period>
    <AdaptationSet mimeType="video/mp4" codecs="avc1.4d401f">
      <Representation id="low" bandwidth="500000" width="640" height="360">
        <BaseURL>low/stream.m4v</BaseURL>
      </Representation>
      <Representation id="high" bandwidth="1800000" width="1280" height="720">
        <BaseURL>high/stream.m4v</BaseURL>
      </Representation>
    </AdaptationSet>
  </Period>
</MPD>
''', Uri.parse('https://cdn.example/content/manifest.mpd'));
      expect(variants, hasLength(2));
      expect(variants.first.url.toString(), 'https://cdn.example/content/assets/low/stream.m4v');
      expect(variants.last.height, 720);
      expect(variants.last.bandwidth, 1800000);
      expect(variants.last.mimeType, 'video/mp4');
      expect(variants.last.codecs, 'avc1.4d401f');
    });

    test('does not expose the MPD URL as a representation without BaseURL', () {
      final variants = parser.parseDash('''
<MPD xmlns="urn:mpeg:dash:schema:mpd:2011">
  <Period>
    <AdaptationSet mimeType="video/mp4">
      <Representation id="segmented" bandwidth="800000">
        <SegmentTemplate media="chunk-\$Number\$.m4s" initialization="init.mp4"/>
      </Representation>
    </AdaptationSet>
  </Period>
</MPD>
''', Uri.parse('https://cdn.example/manifest.mpd'));
      expect(variants, isEmpty);
    });

    test('inherits BaseURL from Period when Representation omits it', () {
      final variants = parser.parseDash('''
<MPD xmlns="urn:mpeg:dash:schema:mpd:2011">
  <Period><BaseURL>period-assets/</BaseURL>
    <AdaptationSet mimeType="video/mp4">
      <Representation id="video" bandwidth="900000" height="720"><BaseURL>video.m4v</BaseURL></Representation>
    </AdaptationSet>
  </Period>
</MPD>
''', Uri.parse('https://cdn.example/content/manifest.mpd'));
      expect(variants, hasLength(1));
      expect(variants.single.url.toString(), 'https://cdn.example/content/period-assets/video.m4v');
    });

    test('returns empty when MPD has no representations', () {
      expect(parser.parseDash('<MPD><Period/></MPD>',
          Uri.parse('https://cdn.example/manifest.mpd')), isEmpty);
    });
  });
}
