import 'dart:convert';
import 'dart:io';

/// A single bounded chunk copied from a MediaSource SourceBuffer append call.
class MediaBridgeChunk {
  const MediaBridgeChunk({
    required this.bufferId,
    required this.appendId,
    required this.chunkIndex,
    required this.chunkCount,
    required this.bytes,
  });

  final int bufferId;
  final int appendId;
  final int chunkIndex;
  final int chunkCount;
  final List<int> bytes;

  static const prefix = 'WEBCAST_MSE_CHUNK:';
  static const maxChunkBytes = 24 * 1024;

  static MediaBridgeChunk? tryParseMessage(String message) {
    if (!message.startsWith(prefix) || message.length > 48 * 1024) return null;
    try {
      final value = jsonDecode(message.substring(prefix.length));
      if (value is! Map<String, dynamic>) return null;
      final bufferId = value['bufferId'];
      final appendId = value['appendId'];
      final chunkIndex = value['chunkIndex'];
      final chunkCount = value['chunkCount'];
      final encoded = value['data'];
      if (bufferId is! int || appendId is! int || chunkIndex is! int ||
          chunkCount is! int || encoded is! String) {
        return null;
      }
      if (bufferId < 0 || appendId < 0 || chunkIndex < 0 ||
          chunkCount < 1 || chunkIndex >= chunkCount ||
          chunkCount > 16384 || encoded.length > 4 * 1024 * 1024) {
        return null;
      }
      final bytes = base64Decode(encoded);
      if (bytes.isEmpty || bytes.length > maxChunkBytes) return null;
      return MediaBridgeChunk(
        bufferId: bufferId,
        appendId: appendId,
        chunkIndex: chunkIndex,
        chunkCount: chunkCount,
        bytes: bytes,
      );
    } on FormatException {
      return null;
    } on ArgumentError {
      return null;
    } on TypeError {
      return null;
    }
  }
}

/// Writes captured MSE chunks incrementally to temporary files.
///
/// Files are diagnostic intermediates, not guaranteed playable media. The
/// store rejects out-of-order chunks and enforces a strict aggregate limit.
class MediaBridgeCaptureStore {
  MediaBridgeCaptureStore({
    required this.directory,
    this.maxTotalBytes = 128 * 1024 * 1024,
  });

  final Directory directory;
  final int maxTotalBytes;
  final Map<int, IOSink> _sinks = {};
  final Map<int, int> _nextAppend = {};
  final Map<int, int> _nextChunk = {};
  final Map<int, int> _currentChunkCount = {};
  final Map<int, int> _trackBytes = {};
  int _totalBytes = 0;
  bool _closed = false;

  int get totalBytes => _totalBytes;
  Map<int, int> get trackBytes => Map.unmodifiable(_trackBytes);

  Future<void> initialize() async {
    await directory.create(recursive: true);
  }

  Future<bool> accept(MediaBridgeChunk chunk) async {
    if (_closed || chunk.bytes.length > MediaBridgeChunk.maxChunkBytes) {
      return false;
    }
    final append = _nextAppend[chunk.bufferId] ?? 0;
    final expectedChunk = _nextChunk[chunk.bufferId] ?? 0;
    if (chunk.appendId != append || chunk.chunkIndex != expectedChunk) {
      return false;
    }
    final knownCount = _currentChunkCount[chunk.bufferId];
    if (knownCount != null && knownCount != chunk.chunkCount) return false;
    if (_totalBytes + chunk.bytes.length > maxTotalBytes) return false;

    final sink = _sinks.putIfAbsent(
      chunk.bufferId,
      () => File('${directory.path}/mse-buffer-${chunk.bufferId}.bin')
          .openWrite(mode: FileMode.append),
    );
    sink.add(chunk.bytes);
    _totalBytes += chunk.bytes.length;
    _trackBytes[chunk.bufferId] =
        (_trackBytes[chunk.bufferId] ?? 0) + chunk.bytes.length;

    final next = expectedChunk + 1;
    if (next == chunk.chunkCount) {
      _nextAppend[chunk.bufferId] = append + 1;
      _nextChunk[chunk.bufferId] = 0;
      _currentChunkCount.remove(chunk.bufferId);
    } else {
      _nextChunk[chunk.bufferId] = next;
      _currentChunkCount[chunk.bufferId] = chunk.chunkCount;
    }
    return true;
  }

  /// Flushes pending writes and returns the captured per-SourceBuffer files.
  /// The store remains open so the page can continue playing/capturing.
  Future<List<File>> snapshotFiles() async {
    if (_closed) throw StateError('Captura já encerrada.');
    for (final sink in _sinks.values) {
      await sink.flush();
    }
    final files = <File>[];
    for (final id in _trackBytes.keys) {
      final file = File('${directory.path}/mse-buffer-$id.bin');
      if (await file.exists() && await file.length() > 0) files.add(file);
    }
    return files;
  }

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    for (final sink in _sinks.values) {
      await sink.flush();
      await sink.close();
    }
    _sinks.clear();
  }
}
