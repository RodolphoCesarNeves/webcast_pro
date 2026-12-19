import 'package:flutter_test/flutter_test.dart';
import 'package:webcast_pro/services/media_manifest_capture.dart';

void main() {
  final capture = MediaManifestCapture();

  group('MediaManifestCapture', () {
    test('retains HLS master manifest and exposes resolved quality variants', () {
      final items = capture.parse(
        kind: 'HLS',
        url: 'https://cdn.example/live/master.m3u8?token=abc',
        pageUrl: 'https://site.example/watch',
        source: '''
#EXTM3U
#EXT-X-STREAM-INF:BANDWIDTH=1800000,RESOLUTION=1280x720
720/index.m3u8
#EXT-X-STREAM-INF:BANDWIDTH=800000,RESOLUTION=854x480
../480/index.m3u8
''',
      );

      expect(items, hasLength(3));
      expect(items.first.kind, 'HLS');
      expect(items.first.url, 'https://cdn.example/live/master.m3u8?token=abc');
      expect(items[1].url, 'https://cdn.example/live/720/index.m3u8?token=abc');
      expect(items[1].title, 'HLS · 720p');
      expect(items[2].url, 'https://cdn.example/480/index.m3u8?token=abc');
      expect(items.every((item) => item.pageUrl == 'https://site.example/watch'), isTrue);
    });

    test('keeps a media playlist as canonical candidate without exposing TS segments', () {
      final items = capture.parse(
        kind: 'HLS',
        url: 'https://cdn.example/video/index.m3u8',
        source: '''
#EXTM3U
#EXTINF:6.0,
segment-001.ts
#EXTINF:6.0,
segment-002.ts
#EXT-X-ENDLIST
''',
      );

      expect(items, hasLength(1));
      expect(items.single.url, 'https://cdn.example/video/index.m3u8');
      expect(items.single.kind, 'HLS');
    });

    test('maps direct DASH video representations to their real MIME type', () {
      final items = capture.parse(
        kind: 'DASH',
        url: 'https://cdn.example/manifest.mpd',
        source: '''
<MPD xmlns="urn:mpeg:dash:schema:mpd:2011">
  <Period>
    <AdaptationSet mimeType="video/mp4">
      <Representation id="720" bandwidth="900000" height="720">
        <BaseURL>video-720.mp4</BaseURL>
      </Representation>
    </AdaptationSet>
  </Period>
</MPD>
''',
      );

      expect(items, hasLength(2));
      expect(items.first.kind, 'DASH');
      expect(items.last.kind, 'MP4');
      expect(items.last.mimeType, 'video/mp4');
      expect(items.last.url, 'https://cdn.example/video-720.mp4');
      expect(items.last.title, 'DASH · 720p');
    });

    test('does not expose DASH segment templates as direct video URLs', () {
      final items = capture.parse(
        kind: 'DASH',
        url: 'https://cdn.example/manifest.mpd',
        source: '''
<MPD xmlns="urn:mpeg:dash:schema:mpd:2011">
  <Period>
    <AdaptationSet mimeType="video/mp4">
      <Representation id="segmented">
        <SegmentTemplate media="chunk-\$Number\$.m4s" initialization="init.mp4"/>
      </Representation>
    </AdaptationSet>
  </Period>
</MPD>
''',
      );

      expect(items, hasLength(1));
      expect(items.single.url, 'https://cdn.example/manifest.mpd');
      expect(items.single.kind, 'DASH');
    });

    test('preserves the manifest candidate if the body is malformed or too large', () {
      final malformed = capture.parse(
        kind: 'DASH',
        url: 'https://cdn.example/manifest.mpd',
        source: '<MPD><broken>',
      );
      final oversized = capture.parse(
        kind: 'HLS',
        url: 'https://cdn.example/master.m3u8',
        source: List<String>.filled(131073, 'x').join(),
      );

      expect(malformed, hasLength(1));
      expect(malformed.single.kind, 'DASH');
      expect(oversized, hasLength(1));
      expect(oversized.single.kind, 'HLS');
    });

    test('rejects unknown manifest kinds', () {
      expect(
        capture.parse(
          kind: 'UNKNOWN',
          url: 'https://cdn.example/manifest',
          source: '#EXTM3U',
        ),
        isEmpty,
      );
    });
  });
}
