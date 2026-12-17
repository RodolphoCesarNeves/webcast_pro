import 'package:flutter_test/flutter_test.dart';
import 'package:webcast_pro/services/media_sniffer.dart';

void main() {
  group('MediaSniffer', () {
    final sniffer = MediaSniffer();
    test('identifica MP4', () => expect(sniffer.parse('https://cdn.example/video.mp4')?.kind, 'MP4'));
    test('identifica HLS com query string', () => expect(sniffer.parse('https://cdn.example/live.m3u8?t=1')?.kind, 'HLS'));
    test('identifica DASH', () => expect(sniffer.parse('https://cdn.example/live.mpd')?.kind, 'DASH'));
    test('identifica WebM', () => expect(sniffer.parse('https://cdn.example/live.webm')?.kind, 'WebM'));
    test('ignora páginas HTML', () => expect(sniffer.parse('https://example.org/watch'), isNull));
    test('rejeita esquemas não HTTP', () => expect(sniffer.parse('file:///video.mp4'), isNull));
  });
}
