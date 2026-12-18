import 'package:flutter_test/flutter_test.dart';
import 'package:webcast_pro/services/media_sniffer.dart';

void main() {
  group('MediaSniffer', () {
    final sniffer = MediaSniffer();

    test('identifica MP4', () {
      expect(sniffer.parse('https://cdn.example/video.mp4')?.kind, 'MP4');
    });
    test('identifica HLS com query string', () {
      expect(sniffer.parse('https://cdn.example/live.m3u8?t=1')?.kind, 'HLS');
    });
    test('identifica DASH', () {
      expect(sniffer.parse('https://cdn.example/live.mpd')?.kind, 'DASH');
    });
    test('identifica WebM', () => expect(sniffer.parse('https://cdn.example/live.webm')?.kind, 'WebM'));
    test('identifica extensão no meio do caminho e mantém URL original', () {
      const url = 'https://cdn.example/video.mp4/manifest?token=signed';
      final item = sniffer.parse(url);
      expect(item?.kind, 'MP4');
      expect(item?.url, url);
    });
    test('identifica extensão dentro de parâmetro de consulta', () {
      expect(sniffer.parse('https://cdn.example/proxy?source=movie.m3u8&token=x')?.kind, 'HLS');
    });
    test('identifica extensão em URL aninhada codificada', () {
      expect(sniffer.parse('https://cdn.example/proxy?src=https%3A%2F%2Fmedia.example%2Fmovie%252Empd')?.kind, 'DASH');
    });
    test('identifica mídia sem extensão pelo MIME type', () {
      expect(
        sniffer.parse(
          'https://cdn.example/stream?id=123',
          mimeType: 'application/vnd.apple.mpegurl; charset=utf-8',
        )?.kind,
        'HLS',
      );
    });
    test('preserva MIME normalizado no item', () {
      final item = sniffer.parse(
        'https://cdn.example/stream',
        mimeType: 'video/mp4; codecs="avc1"',
      );
      expect(item?.mimeType, 'video/mp4');
      expect(item?.kind, 'MP4');
    });
    test('usa nome decodificado como título padrão', () {
      expect(
        sniffer.parse('https://cdn.example/Noite%20Feliz.mp4')?.title,
        'Noite Feliz.mp4',
      );
    });
    test('aceita URL HTTP de video sem extensão quando veio de elemento de mídia', () {
      final item = sniffer.parse(
        'https://cdn.example/watch?id=stream-42',
        allowUnknownStream: true,
        title: 'Fluxo de mídia detectado',
      );
      expect(item?.kind, 'STREAM');
      expect(item?.url, 'https://cdn.example/watch?id=stream-42');
    });
    test('continua rejeitando URL desconhecida sem autorização explícita', () {
      expect(sniffer.parse('https://example.org/watch?id=1'), isNull);
    });
    test('ignora páginas HTML', () {
      expect(sniffer.parse('https://example.org/watch'), isNull);
    });
    test('rejeita esquemas não HTTP', () {
      expect(sniffer.parse('file:///video.mp4'), isNull);
    });
    test('rejeita URLs com credenciais embutidas', () {
      expect(sniffer.parse('https://user:pass@cdn.example/video.mp4'), isNull);
    });
    test('rejeita URL sem host', () {
      expect(sniffer.parse('https:///video.mp4'), isNull);
    });
    test('reconhece extensão sem diferenciar maiúsculas e minúsculas', () {
      expect(sniffer.parse('https://cdn.example/VIDEO.MP4?token=abc')?.kind, 'MP4');
    });
    test('não falha com segmento de URL contendo escape inválido', () {
      expect(sniffer.parse('https://cdn.example/video%ZZ.mp4')?.kind, 'MP4');
    });
  });
}
