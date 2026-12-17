import 'package:http/http.dart' as http;
import '../domain/cast_device.dart';

class RokuAdapter {
  Future<void> launch(CastDevice device, String appId) async {
    final uri = Uri.parse('http://${device.address}:8060/launch/$appId');
    final response = await http.post(uri).timeout(const Duration(seconds: 5));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception('Roku ECP respondeu HTTP ${response.statusCode}');
    }
  }

  Future<void> playVideo(CastDevice device, Uri media, {String? title}) async {
    if (!['http', 'https'].contains(media.scheme)) {
      throw ArgumentError.value(media, 'media', 'A mídia precisa usar HTTP ou HTTPS.');
    }
    final target = Uri.parse('http://${device.address}:8060/input').replace(queryParameters: {
      'url': media.toString(),
      'mediaType': 'movie',
      if (title != null) 'title': title,
    });
    final response = await http.post(target).timeout(const Duration(seconds: 8));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception('Falha no comando Roku ECP: ${response.statusCode}');
    }
  }
}
