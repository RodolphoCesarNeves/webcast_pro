import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:webcast_pro/services/media_bridge_http_server.dart';

void main() {
  group('MediaBridgeHttpServer', () {
    late Directory directory;
    late File mediaFile;
    late MediaBridgeHttpServer server;

    setUp(() async {
      directory = await Directory.systemTemp.createTemp('webcast-http-test-');
      mediaFile = File('${directory.path}/sample.mp4');
      await mediaFile.writeAsBytes(utf8.encode('0123456789'));
      server = MediaBridgeHttpServer();
    });

    tearDown(() async {
      await server.close();
      await directory.delete(recursive: true);
    });

    test('serves full media and supports HEAD', () async {
      final uri = await server.start(
        file: mediaFile,
        contentType: 'video/mp4',
        bindAddress: InternetAddress.loopbackIPv4,
        advertisedHost: '127.0.0.1',
      );
      final client = HttpClient();
      try {
        final get = await client.getUrl(uri);
        final getResponse = await get.close();
        expect(getResponse.statusCode, HttpStatus.ok);
        expect(getResponse.headers.value(HttpHeaders.acceptRangesHeader), 'bytes');
        expect(await utf8.decoder.bind(getResponse).join(), '0123456789');

        final head = await client.headUrl(uri);
        final headResponse = await head.close();
        expect(headResponse.statusCode, HttpStatus.ok);
        expect(headResponse.contentLength, 10);
        expect(await headResponse.drain(), isNull);
      } finally {
        client.close(force: true);
      }
    });

    test('serves a byte range and rejects an invalid range', () async {
      final uri = await server.start(
        file: mediaFile,
        contentType: 'video/mp4',
        bindAddress: InternetAddress.loopbackIPv4,
        advertisedHost: '127.0.0.1',
      );
      final client = HttpClient();
      try {
        final request = await client.getUrl(uri);
        request.headers.set(HttpHeaders.rangeHeader, 'bytes=2-5');
        final response = await request.close();
        expect(response.statusCode, HttpStatus.partialContent);
        expect(response.headers.value(HttpHeaders.contentRangeHeader), 'bytes 2-5/10');
        expect(await utf8.decoder.bind(response).join(), '2345');

        final invalid = await client.getUrl(uri);
        invalid.headers.set(HttpHeaders.rangeHeader, 'bytes=30-40');
        final invalidResponse = await invalid.close();
        expect(invalidResponse.statusCode, HttpStatus.requestedRangeNotSatisfiable);
        expect(invalidResponse.headers.value(HttpHeaders.contentRangeHeader), 'bytes */10');
        await invalidResponse.drain();
      } finally {
        client.close(force: true);
      }
    });

    test('uses an unguessable endpoint and rejects unknown paths', () async {
      final uri = await server.start(
        file: mediaFile,
        contentType: 'video/mp4',
        bindAddress: InternetAddress.loopbackIPv4,
        advertisedHost: '127.0.0.1',
      );
      expect(uri.path, startsWith('/media/'));
      expect(uri.path.length, greaterThan(40));
      final wrong = uri.replace(path: '/media/not-the-token');
      final client = HttpClient();
      try {
        final request = await client.getUrl(wrong);
        final response = await request.close();
        expect(response.statusCode, HttpStatus.notFound);
        await response.drain();
      } finally {
        client.close(force: true);
      }
    });
  });
}
