import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

/// Local HLS relay for receivers that cannot access the browser's media URL.
/// Only explicitly authorized upstream hosts may be contacted.
class HlsRelayProxy {
  HlsRelayProxy({required Set<String> allowedHosts, Map<String, String> upstreamHeaders = const {}, HttpClient? client})
      : _allowedHosts = allowedHosts.map((host) => host.toLowerCase()).toSet(),
        _upstreamHeaders = Map.unmodifiable(upstreamHeaders),
        _client = client ?? HttpClient();

  final Set<String> _allowedHosts;
  final Map<String, String> _upstreamHeaders;
  final HttpClient _client;
  HttpServer? _server;
  String? _token;
  String? _advertisedHost;

  Uri? get localManifestUri {
    final server = _server;
    if (server == null || _token == null || _advertisedHost == null) return null;
    return Uri(scheme: 'http', host: _advertisedHost!, port: server.port, path: '/hls/$_token');
  }

  Future<Uri> start({required Uri manifestUri, required String advertisedHost, InternetAddress? bindAddress}) async {
    await close();
    _validateTarget(manifestUri);
    if (advertisedHost.trim().isEmpty) throw ArgumentError.value(advertisedHost);
    _token = base64Url.encode(List<int>.generate(32, (_) => Random.secure().nextInt(256))).replaceAll('=', '');
    _advertisedHost = advertisedHost;
    _server = await HttpServer.bind(bindAddress ?? InternetAddress.anyIPv4, 0);
    _server!.listen((request) => unawaited(_handle(request)));
    final base = localManifestUri!;
    final encoded = base64Url.encode(utf8.encode(manifestUri.toString())).replaceAll('=', '');
    return base.replace(queryParameters: {'u': encoded});
  }

  Future<void> _handle(HttpRequest request) async {
    final token = _token;
    if (token == null || (request.method != 'GET' && request.method != 'HEAD')) {
      request.response.statusCode = HttpStatus.notFound;
      await request.response.close();
      return;
    }
    Uri target;
    try {
      final prefix = '/hls/$token/';
      final encoded = request.uri.path == '/hls/$token'
          ? request.uri.queryParameters['u']
          : request.uri.path.startsWith(prefix) ? request.uri.path.substring(prefix.length) : null;
      if (encoded == null) throw const FormatException('Unknown relay path');
      target = Uri.parse(utf8.decode(base64Url.decode(base64Url.normalize(encoded))));
      _validateTarget(target);
    } catch (_) {
      request.response.statusCode = HttpStatus.forbidden;
      await request.response.close();
      return;
    }

    try {
      final upstream = await _client.openUrl(request.method, target);
      upstream.followRedirects = false;
      upstream.headers.set(HttpHeaders.acceptEncodingHeader, 'identity');
      for (final entry in _upstreamHeaders.entries) {
        if (!const {'host', 'connection', 'content-length'}.contains(entry.key.toLowerCase())) {
          upstream.headers.set(entry.key, entry.value);
        }
      }
      final range = request.headers.value(HttpHeaders.rangeHeader);
      if (range != null) upstream.headers.set(HttpHeaders.rangeHeader, range);
      final upstreamResponse = await upstream.close();
      final response = request.response;
      response.statusCode = upstreamResponse.statusCode;
      for (final name in [HttpHeaders.contentTypeHeader, HttpHeaders.contentRangeHeader,
        HttpHeaders.acceptRangesHeader, HttpHeaders.etagHeader, HttpHeaders.lastModifiedHeader]) {
        final value = upstreamResponse.headers.value(name);
        if (value != null) response.headers.set(name, value);
      }
      response.headers.set(HttpHeaders.cacheControlHeader, 'no-store');
      final mime = upstreamResponse.headers.contentType?.mimeType.toLowerCase() ?? '';
      final playlist = target.path.toLowerCase().endsWith('.m3u8') || mime.contains('mpegurl');
      if (request.method == 'HEAD') {
        if (upstreamResponse.contentLength >= 0) response.headers.contentLength = upstreamResponse.contentLength;
        await response.close();
        return;
      }
      if (playlist && upstreamResponse.statusCode >= 200 && upstreamResponse.statusCode < 300) {
        final bytes = await upstreamResponse.fold<List<int>>(<int>[], (b, c) => b..addAll(c));
        if (bytes.length > 2 * 1024 * 1024) {
          response.statusCode = 413;
          await response.close();
          return;
        }
        final rewritten = utf8.encode(_rewritePlaylist(utf8.decode(bytes), target));
        response.headers..set(HttpHeaders.contentTypeHeader, 'application/vnd.apple.mpegurl')
          ..contentLength = rewritten.length;
        response.add(rewritten);
        await response.close();
        return;
      }
      await response.addStream(upstreamResponse);
      await response.close();
    } catch (_) {
      try {
        request.response.statusCode = HttpStatus.badGateway;
        await request.response.close();
      } catch (_) {
        // The downstream connection may already have been closed.
      }
    }
  }

  String _rewritePlaylist(String source, Uri base) {
    return source.split(RegExp(r'\r?\n')).map((line) {
      final value = line.trim();
      if (value.isEmpty) return line;
      if (!value.startsWith('#')) {
        final uri = _resolveAllowed(base, value);
        return uri == null ? line : _localPath(uri);
      }
      return line.replaceAllMapped(RegExp(r'URI="([^"]+)"'), (match) {
        final uri = _resolveAllowed(base, match.group(1)!);
        return uri == null ? match.group(0)! : 'URI="\${_localPath(uri)}"';
      });
    }).join('\n');
  }

  Uri? _resolveAllowed(Uri base, String reference) {
    final uri = base.resolve(reference.trim());
    try { _validateTarget(uri); return uri; } on ArgumentError { return null; }
  }

  String _localPath(Uri target) {
    final encoded = base64Url.encode(utf8.encode(target.toString())).replaceAll('=', '');
    return '/hls/$_token/$encoded';
  }

  void _validateTarget(Uri uri) {
    if (!const {'http', 'https'}.contains(uri.scheme.toLowerCase()) || uri.host.isEmpty ||
        uri.userInfo.isNotEmpty || !_allowedHosts.contains(uri.host.toLowerCase())) {
      throw ArgumentError.value(uri, 'uri', 'Upstream host is not authorized');
    }
  }

  Future<void> close() async {
    final server = _server; _server = null; _token = null; _advertisedHost = null;
    await server?.close(force: true);
  }

  Future<void> dispose() async { await close(); _client.close(force: true); }
}
