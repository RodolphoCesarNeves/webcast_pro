import 'dart:io';
import 'dart:async';
import 'package:http/http.dart' as http;
import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as shelf_io;
import 'package:shelf_router/shelf_router.dart';

class LocalProxyService {
  HttpServer? _server;
  String userAgent = 'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 Chrome/120 Mobile Safari/537.36';
  String? referer;
  String? cookie;

  Future<Uri> start() async {
    if (_server != null) return Uri.parse('http://${_server!.address.address}:${_server!.port}/proxy');
    final router = Router()..get('/proxy', _proxy);
    _server = await shelf_io.serve(
      Pipeline().addHandler(router),
      InternetAddress.anyIPv4,
      0,
    );
    return Uri.parse('http://${_server!.address.address}:${_server!.port}/proxy');
  }

  Future<Response> _proxy(Request request) async {
    final target = request.url.queryParameters['url'];
    final uri = target == null ? null : Uri.tryParse(target);
    if (uri == null || !['http', 'https'].contains(uri.scheme)) {
      return Response(400, body: 'Parâmetro url inválido');
    }
    final client = http.Client();
    try {
      final upstream = await client.send(http.Request(request.method, uri)
        ..headers.addAll({
          'User-Agent': userAgent,
          if (referer != null) 'Referer': referer!,
          if (cookie != null) 'Cookie': cookie!,
          if (request.headers['range'] != null) 'Range': request.headers['range']!,
        }));
      return Response(upstream.statusCode,
          body: upstream.stream.transform(_closeClientOnDone(client)),
          headers: {
            'content-type': upstream.headers['content-type'] ?? 'application/octet-stream',
            if (upstream.headers['content-length'] != null) 'content-length': upstream.headers['content-length']!,
            if (upstream.headers['content-range'] != null) 'content-range': upstream.headers['content-range']!,
            if (upstream.headers['accept-ranges'] != null) 'accept-ranges': upstream.headers['accept-ranges']!,
            'access-control-allow-origin': '*',
            'cache-control': 'no-store',
          });
    } catch (e) {
      client.close();
      return Response.internalServerError(body: 'Proxy error: $e');
    }
  }

  StreamTransformer<List<int>, List<int>> _closeClientOnDone(http.Client client) =>
      StreamTransformer.fromHandlers(
        handleDone: (sink) {
          client.close();
          sink.close();
        },
        handleError: (error, stack, sink) {
          client.close();
          sink.addError(error, stack);
        },
      );

  Future<void> stop() async {
    await _server?.close(force: true);
    _server = null;
  }
}
