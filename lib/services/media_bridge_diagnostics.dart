import 'dart:convert';

/// Metadata observed from a Media Source Extensions SourceBuffer.
///
/// This intentionally contains no media bytes. It is safe diagnostic data
/// used to identify whether a page is feeding fragmented media to MSE.
class MediaBridgeBufferInfo {
  const MediaBridgeBufferInfo({
    required this.bufferId,
    required this.mimeType,
    required this.appendCount,
    required this.lastAppendBytes,
    required this.totalAppendedBytes,
  });

  final int bufferId;
  final String mimeType;
  final int appendCount;
  final int lastAppendBytes;
  final int totalAppendedBytes;

  static MediaBridgeBufferInfo? tryParseMessage(String message) {
    const prefix = 'WEBCAST_MSE_BUFFER:';
    if (!message.startsWith(prefix)) return null;
    try {
      final decoded = Uri.decodeComponent(message.substring(prefix.length));
      final value = jsonDecode(decoded);
      if (value is! Map<String, dynamic>) return null;
      final id = value['id'];
      final mime = value['mime'];
      final count = value['count'];
      final last = value['lastBytes'];
      final total = value['totalBytes'];
      if (id is! int || mime is! String || count is! int ||
          last is! int || total is! int) {
        return null;
      }
      if (id < 0 || count < 0 || last < 0 || total < 0 ||
          mime.length > 256) {
        return null;
      }
      return MediaBridgeBufferInfo(
        bufferId: id,
        mimeType: mime,
        appendCount: count,
        lastAppendBytes: last,
        totalAppendedBytes: total,
      );
    } on FormatException {
      return null;
    } on ArgumentError {
      return null;
    } on TypeError {
      return null;
    }
  }

  String get summary {
    final kb = (totalAppendedBytes / 1024).toStringAsFixed(1);
    final format = mimeType.isEmpty ? 'tipo não informado' : mimeType;
    return 'Buffer $bufferId · $format · $appendCount fragmentos · $kb KB observados';
  }
}
