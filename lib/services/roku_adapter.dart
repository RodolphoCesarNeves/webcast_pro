import 'package:http/http.dart' as http;
import '../domain/cast_device.dart';

class RokuAdapter {
  RokuAdapter({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  Uri _endpoint(CastDevice device, String path) =>
      Uri(scheme: 'http', host: device.address, port: 8060, path: path);

  Future<void> launch(CastDevice device, String appId) async {
    if (appId.trim().isEmpty || appId.contains('/') || appId.contains('..')) {
      throw ArgumentError.value(appId, 'appId', 'ID de aplicativo Roku inválido.');
    }
    final response = await _client
        .post(_endpoint(device, '/launch/$appId'))
        .timeout(const Duration(seconds: 5));
    _ensureSuccess(response.statusCode);
  }

  Future<void> playVideo(
    CastDevice device,
    Uri media, {
    String? title,
  }) async {
    if (!const ['http', 'https'].contains(media.scheme) || media.host.isEmpty) {
      throw ArgumentError.value(media, 'media', 'A mídia precisa usar HTTP ou HTTPS.');
    }
    final target = _endpoint(device, '/input').replace(queryParameters: {
      'url': media.toString(),
      'mediaType': 'movie',
      if (title != null && title.trim().isNotEmpty) 'title': title.trim(),
    });
    final response = await _client
        .post(target)
        .timeout(const Duration(seconds: 8));
    _ensureSuccess(response.statusCode);
  }

  void _ensureSuccess(int statusCode) {
    if (statusCode < 200 || statusCode >= 300) {
      throw http.ClientException('Roku ECP respondeu HTTP $statusCode');
    }
  }

  void close() => _client.close();
}
