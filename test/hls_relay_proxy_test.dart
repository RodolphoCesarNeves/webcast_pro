import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:webcast_pro/services/hls_relay_proxy.dart';

void main() {
  group('HlsRelayProxy', () {
    late HttpServer upstream;
    late HlsRelayProxy relay;
    late Uri manifestUri;

    setUp(() async {
      upstream = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      upstream.listen((request) async {
        if (request.uri.path == '/master.m3u8') {
          request.response.headers.contentType = ContentType('application', 'vnd.apple.mpegurl');
          request.response.write('#EXTM3U\n#EXT-X-KEY:METHOD=AES-128,URI="key.bin"\n#EXTINF:4,\nsegment.ts\n#EXT-X-ENDLIST\n');
        } else if (request.uri.path == '/segment.ts') {
          request.response.statusCode = request.headers.value(HttpHeaders.rangeHeader) == 'bytes=1-2'
              ? HttpStatus.partialContent : HttpStatus.ok;
          request.response.headers.set(HttpHeaders.acceptRangesHeader, 'bytes');
          request.response.headers.set(HttpHeaders.contentRangeHeader, 'bytes 1-2/4');
          request.response.add(utf8.encode('AT'));
        } else {
          request.response.statusCode = HttpStatus.notFound;
        }
        await request.response.close();
      });
      manifestUri = Uri(scheme: 'http', host: '127.0.0.1', port: upstream.port, path: '/master.m3u8');
      relay = HlsRelayProxy(allowedHosts: {'127.0.0.1'});
    });

    tearDown(() async {
      await relay.dispose();
      await upstream.close(force: true);
    });

    test('rewrites playlist, key and segment references to local relay', () async {
      final local = await relay.start(manifestUri: manifestUri, advertisedHost: '127.0.0.1');
      final client = HttpClient();
      try {
        final response = await (await client.getUrl(local)).close();
        final body = await utf8.decodeStream(response);
        expect(response.statusCode, HttpStatus.ok);
        expect(body, contains('#EXTM3U'));
        expect(body, contains('URI="/hls/'));
        expect(body, contains('/hls/'));
        expect(body, isNot(contains('segment.ts')));
        expect(body, isNot(contains('http://127.0.0.1:\${upstream.port}')));
      } finally {
        client.close(force: true);
      }
    });

    test('forwards Range requests to media segments', () async {
      final local = await relay.start(manifestUri: manifestUri, advertisedHost: '127.0.0.1');
      final client = HttpClient();
      try {
        final response = await (await client.getUrl(local)).close();
        final body = await utf8.decodeStream(response);
        final segmentPath = body.split('\n').firstWhere((line) => line.startsWith('/hls/'));
        final request = await client.getUrl(local.resolve(segmentPath));
        request.headers.set(HttpHeaders.rangeHeader, 'bytes=1-2');
        final segment = await request.close();
        expect(segment.statusCode, HttpStatus.partialContent);
        expect(await utf8.decodeStream(segment), 'AT');
      } finally {
        client.close(force: true);
      }
    });

    test('rejects upstream hosts outside the allowlist', () async {
      expect(
        () => relay.start(
          manifestUri: Uri.parse('http://example.invalid/master.m3u8'),
          advertisedHost: '127.0.0.1',
        ),
        throwsArgumentError,
      );
    });
  });
}
