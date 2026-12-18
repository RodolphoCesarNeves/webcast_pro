import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:webcast_pro/services/media_bridge_diagnostics.dart';

void main() {
  group('MediaBridgeBufferInfo', () {
    test('parses MSE buffer metadata', () {
      final payload = Uri.encodeComponent(jsonEncode({
        'id': 2,
        'mime': 'video/mp4; codecs="avc1.640028"',
        'count': 8,
        'lastBytes': 4096,
        'totalBytes': 32768,
      }));

      final result = MediaBridgeBufferInfo.tryParseMessage(
        'WEBCAST_MSE_BUFFER:$payload',
      );

      expect(result, isNotNull);
      expect(result!.bufferId, 2);
      expect(result.mimeType, contains('video/mp4'));
      expect(result.appendCount, 8);
      expect(result.lastAppendBytes, 4096);
      expect(result.totalAppendedBytes, 32768);
    });

    test('rejects unrelated and malformed messages', () {
      expect(MediaBridgeBufferInfo.tryParseMessage('WEBCAST_PLAYER_ACTIVE:x'), isNull);
      expect(MediaBridgeBufferInfo.tryParseMessage('WEBCAST_MSE_BUFFER:%'), isNull);
      expect(
        MediaBridgeBufferInfo.tryParseMessage(
          'WEBCAST_MSE_BUFFER:${Uri.encodeComponent(jsonEncode({'id': 'bad'}))}',
        ),
        isNull,
      );
    });

    test('formats a concise diagnostic summary', () {
      const info = MediaBridgeBufferInfo(
        bufferId: 0,
        mimeType: 'audio/mp4',
        appendCount: 3,
        lastAppendBytes: 1024,
        totalAppendedBytes: 3072,
      );
      expect(info.summary, contains('audio/mp4'));
      expect(info.summary, contains('3 fragmentos'));
    });
  });
}
