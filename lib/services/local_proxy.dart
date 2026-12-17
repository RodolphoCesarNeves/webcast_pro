import 'dart:async';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as shelf_io;
import 'package:shelf_router/shelf_router.dart';

class LocalProxyService {
  LocalProxyService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
  HttpServer? _server;
  String userAgent =
      'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 Chrome/120 Mobile Safari/537.36';
  String? referer;
  String? cookie;

  Future<Uri> start() async {
    final running = _server;
    if (running != null) {
      return Uri.parse('http://${running.address.address}:${running.port}/proxy');
    }
    final router = Router()..get('/proxy', _proxy);
    _server = await shelf_io.serve(
      const Pipeline().addHandler(router.call),
      InternetAddress.anyIPv4,
      0,
    );
    return Uri.parse(
      'http://${_server!.address.address}:${_server!.port}/proxy',
    );
  }

  Future<Response> _proxy(Request request) async {
    final rawTarget = request.url.queryParameters['url'];
    final target = rawTarget == null ? null : Uri.tryParse(rawTarget);
    if (target == null ||
        !const ['http', 'https'].contains(target.scheme) ||
        target.host.isEmpty ||
        target.userInfo.isNotEmpty) {
      return Response(400, body: 'Parâmetro url inválido');
    }
    final upstreamRequest = http.Request(request.method, target)
      ..headers.addAll({
        'User-Agent': userAgent,
        if (referer != null) 'Referer': referer!,
        if (cookie != null) 'Cookie': cookie!,
        if (request.headers['range'] != null)
          'Range': request.headers['range']!,
      });

    try {
      final upstream = await _client.send(upstreamRequest);
      final headers = <String, String>{
        'content-type':
            upstream.headers['content-type'] ?? 'application/octet-stream',
        'access-control-allow-origin': '*',
        'cache-control': 'no-store',
      };
      for (final key in [
        'content-length',
        'content-range',
        'accept-ranges',
        'last-modified',
        'etag',
      ]) {
        final value = upstream.headers[key];
        if (value != null) headers[key] = value;
      }
      return Response(
        upstream.statusCode,
        body: upstream.stream,
        headers: headers,
      );
    } on http.ClientException catch (error) {
      return Response.internalServerError(body: 'Proxy error: $error');
    } on SocketException catch (error) {
      return Response.internalServerError(body: 'Proxy error: $error');
    }
  }

  Future<void> stop() async {
    await _server?.close(force: true);
    _server = null;
    _client.close();
  }
}
