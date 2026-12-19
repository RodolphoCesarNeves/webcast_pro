import 'dart:io';
import 'dart:math';

/// Serves a captured media file to receivers on the same local network.
///
/// Each session uses a high-entropy unguessable path and supports byte ranges,
/// which are required by many TV media clients. This class does not claim that
/// an arbitrary MSE buffer is a complete playable file.
class MediaBridgeHttpServer {
  HttpServer? _server;
  String? _token;
  String? _advertisedHost;

  Uri? get mediaUri {
    final server = _server;
    final token = _token;
    final host = _advertisedHost;
    if (server == null || token == null || host == null) return null;
    return Uri(scheme: 'http', host: host, port: server.port, path: '/media/$token');
  }

  Future<Uri> start({
    required File file,
    required String contentType,
    InternetAddress? bindAddress,
    String? advertisedHost,
  }) async {
    await close();
    if (!await file.exists()) throw FileSystemException('Arquivo de mídia não encontrado', file.path);
    final length = await file.length();
    if (length <= 0) throw const FormatException('Arquivo de mídia vazio.');
    final address = bindAddress ?? InternetAddress.anyIPv4;
    _advertisedHost = advertisedHost ?? await _findLanAddress();
    if (_advertisedHost == null || _advertisedHost!.isEmpty) {
      throw const SocketException('Não foi possível identificar o endereço IPv4 da rede local.');
    }
    _token = List<int>.generate(32, (_) => Random.secure().nextInt(256))
        .map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();
    _server = await HttpServer.bind(address, 0);
    _server!.listen((request) => _handle(request, file, contentType, length));
    return mediaUri!;
  }

  Future<String?> _findLanAddress() async {
    final interfaces = await NetworkInterface.list(
      type: InternetAddressType.IPv4,
      includeLoopback: false,
    );
    for (final interface in interfaces) {
      for (final address in interface.addresses) {
        if (!address.isLoopback && !address.isLinkLocal) return address.address;
      }
    }
    return null;
  }

  Future<void> _handle(
    HttpRequest request,
    File file,
    String contentType,
    int length,
  ) async {
    final response = request.response;
    response.headers
      ..set(HttpHeaders.acceptRangesHeader, 'bytes')
      ..set(HttpHeaders.cacheControlHeader, 'no-store')
      ..set(HttpHeaders.contentTypeHeader, contentType);
    if (request.uri.path != '/media/$_token' ||
        (request.method != 'GET' && request.method != 'HEAD')) {
      response.statusCode = HttpStatus.notFound;
      await response.close();
      return;
    }
    if (request.method == 'HEAD') {
      response.headers.contentLength = length;
      response.statusCode = HttpStatus.ok;
      await response.close();
      return;
    }

    final range = request.headers.value(HttpHeaders.rangeHeader);
    if (range == null) {
      response.statusCode = HttpStatus.ok;
      response.headers.contentLength = length;
      await response.addStream(file.openRead());
      await response.close();
      return;
    }

    final match = RegExp(r'^bytes=(\d*)-(\d*)$').firstMatch(range.trim());
    if (match == null || (match[1]!.isEmpty && match[2]!.isEmpty)) {
      response.statusCode = HttpStatus.requestedRangeNotSatisfiable;
      response.headers.set(HttpHeaders.contentRangeHeader, 'bytes */$length');
      await response.close();
      return;
    }
    int start;
    int end;
    if (match[1]!.isEmpty) {
      final suffixLength = int.tryParse(match[2]!);
      if (suffixLength == null || suffixLength <= 0) {
        response.statusCode = HttpStatus.requestedRangeNotSatisfiable;
        response.headers.set(HttpHeaders.contentRangeHeader, 'bytes */$length');
        await response.close();
        return;
      }
      start = max(0, length - suffixLength);
      end = length - 1;
    } else {
      start = int.tryParse(match[1]!) ?? length;
      end = match[2]!.isEmpty ? length - 1 : (int.tryParse(match[2]!) ?? length);
      if (start >= length || end < start) {
        response.statusCode = HttpStatus.requestedRangeNotSatisfiable;
        response.headers.set(HttpHeaders.contentRangeHeader, 'bytes */$length');
        await response.close();
        return;
      }
      end = min(end, length - 1);
    }

    final count = end - start + 1;
    response.statusCode = HttpStatus.partialContent;
    response.headers
      ..contentLength = count
      ..set(HttpHeaders.contentRangeHeader, 'bytes $start-$end/$length');
    await response.addStream(file.openRead(start, end + 1));
    await response.close();
  }

  Future<void> close() async {
    final server = _server;
    _server = null;
    _token = null;
    _advertisedHost = null;
    await server?.close(force: true);
  }
}
