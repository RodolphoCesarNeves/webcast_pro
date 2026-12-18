import 'package:http/http.dart' as http;
import '../../domain/cast_device.dart';
import 'tv_cast_driver.dart';

class DlnaAdapter implements TvCastDriver {
  DlnaAdapter({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
  final Map<String, Uri> _controlUrls = {};

  @override
  String get id => 'dlna-upnp-avtransport';

  @override
  bool supports(CastDevice device) {
    final protocol = device.protocol.toLowerCase();
    return protocol.contains('upnp') || protocol.contains('dlna');
  }

  static Uri? resolveAvTransportControlUrl(Uri descriptionUrl, String xml) {
    final services = RegExp(r'<service\b[^>]*>(.*?)</service>',
        caseSensitive: false, dotAll: true).allMatches(xml);
    for (final service in services) {
      final body = service.group(1) ?? '';
      final type = RegExp(r'<serviceType[^>]*>(.*?)</serviceType>',
              caseSensitive: false, dotAll: true)
          .firstMatch(body)?.group(1)?.trim();
      if (type == null || !type.toLowerCase().contains('avtransport')) continue;
      final path = RegExp(r'<controlURL[^>]*>(.*?)</controlURL>',
              caseSensitive: false, dotAll: true)
          .firstMatch(body)?.group(1)?.trim();
      if (path == null || path.isEmpty) return null;
      final decoded = path.replaceAll('&amp;', '&');
      return descriptionUrl.resolve(decoded);
    }
    return null;
  }

  static String _xmlEscape(String value) => value
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;')
      .replaceAll("'", '&apos;');

  static String buildDidlMetadata(Uri media, {String? title, String? mimeType}) {
    final path = media.path.toLowerCase();
    final mime = mimeType?.split(';').first.trim().toLowerCase() ??
        (path.endsWith('.m3u8')
            ? 'application/vnd.apple.mpegurl'
            : path.endsWith('.mpd')
                ? 'application/dash+xml'
                : path.endsWith('.webm')
                    ? 'video/webm'
                    : 'video/mp4');
    final safeTitle = _xmlEscape(
      title?.trim().isNotEmpty == true ? title!.trim() : 'WebCast Pro',
    );
    final safeUrl = _xmlEscape(media.toString());
    final didl = '<DIDL-Lite xmlns="urn:schemas-upnp-org:metadata-1-0/DIDL-Lite/" '
        'xmlns:dc="http://purl.org/dc/elements/1.1/" '
        'xmlns:upnp="urn:schemas-upnp-org:metadata-1-0/upnp/">'
        '<item id="0" parentID="-1" restricted="1">'
        '<dc:title>$safeTitle</dc:title>'
        '<upnp:class>object.item.videoItem</upnp:class>'
        '<res protocolInfo="http-get:*:$mime:*">$safeUrl</res>'
        '</item></DIDL-Lite>';
    return didl;
  }

  Future<Uri> _controlUrl(CastDevice device) async {
    final cached = _controlUrls[device.address];
    if (cached != null) return cached;
    final description = device.location;
    if (description == null) {
      throw StateError('O dispositivo DLNA não informou a URL de descrição UPnP.');
    }
    final response = await _client.get(description).timeout(const Duration(seconds: 6));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw http.ClientException('Descrição UPnP respondeu HTTP ${response.statusCode}');
    }
    final control = resolveAvTransportControlUrl(description, response.body);
    if (control == null) {
      throw StateError('Este dispositivo não anunciou UPnP AVTransport e não aceita transmissão DLNA. Se for Android TV/Google TV, tente Google Cast; se for uma TV antiga, confirme se o recurso DLNA/MediaRenderer está habilitado.');
    }
    _controlUrls[device.address] = control;
    return control;
  }

  Future<String> _soap(CastDevice device, String action, String arguments) async {
    final url = await _controlUrl(device);
    final body = '<?xml version="1.0" encoding="utf-8"?>'
        '<s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/" '
        's:encodingStyle="http://schemas.xmlsoap.org/soap/encoding/">'
        '<s:Body><u:$action xmlns:u="urn:schemas-upnp-org:service:AVTransport:1">'
        '<InstanceID>0</InstanceID>$arguments'
        '</u:$action></s:Body></s:Envelope>';
    final response = await _client.post(url, headers: {
      'Content-Type': 'text/xml; charset="utf-8"',
      'SOAPAction': '"urn:schemas-upnp-org:service:AVTransport:1#$action"',
    }, body: body).timeout(const Duration(seconds: 10));
    if (response.statusCode < 200 || response.statusCode >= 300 ||
        RegExp(r'<(?:\w+:)?Fault\b', caseSensitive: false).hasMatch(response.body)) {
      throw http.ClientException('DLNA $action falhou (HTTP ${response.statusCode}): ${response.body.substring(0, response.body.length > 500 ? 500 : response.body.length)}');
    }
    return response.body;
  }

  static bool hasStablePlayback(List<String> states) =>
      states.length >= 2 &&
      states[states.length - 1].toUpperCase() == 'PLAYING' &&
      states[states.length - 2].toUpperCase() == 'PLAYING';

  static String? parseTransportState(String xml) {
    return RegExp(r'<(?:\w+:)?CurrentTransportState[^>]*>(.*?)</(?:\w+:)?CurrentTransportState>', caseSensitive: false, dotAll: true)
        .firstMatch(xml)?.group(1)?.trim().toUpperCase();
  }

  Future<String> getTransportState(CastDevice device) async {
    final response = await _soap(device, 'GetTransportInfo', '');
    final state = parseTransportState(response);
    if (state == null || state.isEmpty) {
      throw StateError('A TV não retornou o estado do transporte DLNA.');
    }
    return state;
  }

  @override
  Future<void> connect(CastDevice device) async {
    await _controlUrl(device);
  }

  @override
  Future<void> play(CastDevice device, Uri media, {String? title, String? mimeType}) async {
    if (!const ['http', 'https'].contains(media.scheme) || media.host.isEmpty) {
      throw ArgumentError.value(media, 'media', 'A mídia precisa usar HTTP ou HTTPS.');
    }
    final escaped = _xmlEscape(media.toString());
    final metadata = _xmlEscape(buildDidlMetadata(media, title: title, mimeType: mimeType));
    await _soap(device, 'SetAVTransportURI',
        '<CurrentURI>$escaped</CurrentURI><CurrentURIMetaData>$metadata</CurrentURIMetaData>');
    await _soap(device, 'Play', '<Speed>1</Speed>');
    // SOAP 200 only confirms command acceptance. Confirm the renderer state
    // before reporting a successful transmission to the user.
    String? state;
    final recentStates = <String>[];
    for (var attempt = 0; attempt < 8; attempt++) {
      await Future<void>.delayed(const Duration(milliseconds: 800));
      state = await getTransportState(device);
      recentStates.add(state);
      if (recentStates.length > 2) recentStates.removeAt(0);
      // TRANSITIONING only means the renderer is preparing the resource.
      // Require two consecutive PLAYING observations to avoid false success
      // when a receiver briefly starts and immediately drops the stream.
      if (hasStablePlayback(recentStates)) return;
    }
    throw StateError('A TV aceitou os comandos DLNA, mas não manteve o estado PLAYING (último estado: ${state ?? 'desconhecido'}). Verifique URL, acesso aos segmentos e formato compatível com o MediaRenderer.');
  }

  @override
  Future<void> pause(CastDevice device) => _soap(device, 'Pause', '');

  @override
  Future<void> stop(CastDevice device) => _soap(device, 'Stop', '');

  @override
  Future<void> disconnect(CastDevice device) async {
    _controlUrls.remove(device.address);
  }

  void close() => _client.close();
}
