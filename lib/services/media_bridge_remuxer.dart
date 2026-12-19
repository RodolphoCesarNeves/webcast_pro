import 'dart:io';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

class MediaBridgeRemuxResult {
  const MediaBridgeRemuxResult({required this.file, required this.bytes, required this.samples, required this.tracks});
  final File file; final int bytes; final int samples; final int tracks;
}

/// Remuxa trilhas MSE independentes usando MediaExtractor/MediaMuxer no Android.
class MediaBridgeRemuxer {
  static const _channel = MethodChannel('webcast_pro/media_remux');

  Future<MediaBridgeRemuxResult> remux(List<File> trackFiles) async {
    // Validate caller input before checking the platform so deterministic input
    // errors remain testable on host platforms (CI/Linux, desktop).
    if (trackFiles.isEmpty || trackFiles.length > 8) throw ArgumentError('Informe entre 1 e 8 trilhas.');
    for (final file in trackFiles) {
      if (!await file.exists() || await file.length() == 0) throw FormatException('Trilha ausente ou vazia: ${file.path}');
    }
    if (!Platform.isAndroid) throw UnsupportedError('Reconstrução MSE disponível apenas no Android.');
    final dir = await getTemporaryDirectory();
    final output = File('${dir.path}/webcast_mse_remux_${DateTime.now().microsecondsSinceEpoch}.mp4');
    final response = await _channel.invokeMapMethod<String, dynamic>('remuxMseTracks', {
      'trackPaths': trackFiles.map((file) => file.path).toList(), 'outputPath': output.path,
    });
    if (response == null || response['path'] != output.path) throw const FormatException('Android não confirmou o MP4.');
    if (!await output.exists() || await output.length() == 0) throw const FormatException('MP4 reconstruído não encontrado.');
    return MediaBridgeRemuxResult(file: output, bytes: (response['bytes'] as num).toInt(),
      samples: (response['samples'] as num).toInt(), tracks: (response['tracks'] as num).toInt());
  }
}
