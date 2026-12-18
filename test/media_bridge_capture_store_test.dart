import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:webcast_pro/services/media_bridge_capture_store.dart';

void main() {
  group('MediaBridgeChunk', () {
    test('parses bounded base64 chunks', () {
      final message = 'WEBCAST_MSE_CHUNK:${jsonEncode({
        'bufferId': 1,
        'appendId': 0,
        'chunkIndex': 0,
        'chunkCount': 1,
        'data': base64Encode([1, 2, 3, 4]),
      })}';
      final chunk = MediaBridgeChunk.tryParseMessage(message);
      expect(chunk, isNotNull);
      expect(chunk!.bufferId, 1);
      expect(chunk.bytes, [1, 2, 3, 4]);
    });

    test('rejects malformed, oversized and out-of-range chunks', () {
      expect(MediaBridgeChunk.tryParseMessage('WEBCAST_MSE_CHUNK:%'), isNull);
      expect(MediaBridgeChunk.tryParseMessage('WEBCAST_MSE_CHUNK:${jsonEncode({
        'bufferId': 0, 'appendId': 0, 'chunkIndex': 1,
        'chunkCount': 1, 'data': base64Encode([1]),
      })}'), isNull);
    });
  });

  group('MediaBridgeCaptureStore', () {
    late Directory directory;
    late MediaBridgeCaptureStore store;

    setUp(() async {
      directory = await Directory.systemTemp.createTemp('webcast-mse-test-');
      store = MediaBridgeCaptureStore(directory: directory, maxTotalBytes: 16);
      await store.initialize();
    });

    tearDown(() async {
      await store.close();
      await directory.delete(recursive: true);
    });

    test('writes chunks incrementally and preserves append order', () async {
      final first = MediaBridgeChunk(
        bufferId: 0, appendId: 0, chunkIndex: 0, chunkCount: 2, bytes: [1, 2],
      );
      final second = MediaBridgeChunk(
        bufferId: 0, appendId: 0, chunkIndex: 1, chunkCount: 2, bytes: [3, 4],
      );
      final nextAppend = MediaBridgeChunk(
        bufferId: 0, appendId: 1, chunkIndex: 0, chunkCount: 1, bytes: [5],
      );

      expect(await store.accept(first), isTrue);
      expect(await store.accept(second), isTrue);
      expect(await store.accept(nextAppend), isTrue);
      await store.close();

      final file = File('${directory.path}/mse-buffer-0.bin');
      expect(await file.readAsBytes(), [1, 2, 3, 4, 5]);
      expect(store.totalBytes, 5);
    });

    test('rejects out-of-order chunks and aggregate size overflow', () async {
      final outOfOrder = MediaBridgeChunk(
        bufferId: 2, appendId: 0, chunkIndex: 1, chunkCount: 2, bytes: [1],
      );
      expect(await store.accept(outOfOrder), isFalse);

      final tooLarge = MediaBridgeChunk(
        bufferId: 1, appendId: 0, chunkIndex: 0, chunkCount: 1,
        bytes: List<int>.filled(17, 7),
      );
      expect(await store.accept(tooLarge), isFalse);
      expect(store.totalBytes, 0);
    });
  });
}
