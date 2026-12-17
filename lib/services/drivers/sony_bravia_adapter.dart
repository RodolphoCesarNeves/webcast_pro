import 'package:http/http.dart' as http;

/// Sony BRAVIA IP Control / IRCC driver.
///
/// Enable Settings > Network & Internet > IP control on the TV.
/// Supply the configured Pre-Shared Key (PSK) when authentication is enabled.
/// Media playback itself is delegated to DLNA AVTransport or Google Cast.
class SonyBraviaAdapter {
  SonyBraviaAdapter({http.Client? client, this.port = 80})
      : _client = client ?? http.Client();

  final http.Client _client;
  final int port;
  int _requestId = 1;

  static const Map<String, String> irccCodes = {
    'power': 'AAAAAQAAAAEAAAAVAw==',
    'input': 'AAAAAQAAAAEAAAAlAw==',
    'up': 'AAAAAQAAAAEAAAB0Aw==',
    'down': 'AAAAAQAAAAEAAAB1Aw==',
    'right': 'AAAAAQAAAAEAAAAzAw==',
    'left': 'AAAAAQAAAAEAAAA0Aw==',
    'confirm': 'AAAAAQAAAAEAAABlAw==',
    'back': 'AAAAAgAAAJcAAAAjAw==',
    'home': 'AAAAAQAAAAEAAABgAw==',
    'volumeUp': 'AAAAAQAAAAEAAAASAw==',
    'volumeDown': 'AAAAAQAAAAEAAAATAw==',
    'mute': 'AAAAAQAAAAEAAAAUAw==',
    'play': 'AAAAAgAAAJcAAAAaAw==',
    'pause': 'AAAAAgAAAJcAAAAZAw==',
    'stop': 'AAAAAgAAAJcAAAAYAw==',
  };

  Uri _uri(String path, String address) {
    final host = address.trim();
    if (host.isEmpty || host.contains('/') || host.contains(' ')) {
      throw ArgumentError.value(address, 'address', 'Endereço IP da TV Sony inválido.');
    }
    return Uri(scheme: 'http', host: host, port: port, path: path);
  }

  Map<String, String> _headers(String? psk, {String contentType = 'application/json; charset=UTF-8'}) {
    final headers = <String, String>{'Content-Type': contentType, 'Accept': 'application/json'};
    if (psk != null && psk.isNotEmpty) headers['X-Auth-PSK'] = psk;
    return headers;
  }

  Future<Map<String, dynamic>> _jsonCommand({
    required String address,
    required String service,
    required String method,
    required List<Object?> params,
    String? psk,
  }) async {
    final id = _requestId++;
    final response = await _client.post(
      _uri('/sony/$service', address),
      headers: _headers(psk),
      body: {
        'method': method,
        'params': params,
        'id': id,
        'version': '1.0',
      }.toString(),
    ).timeout(const Duration(seconds: 8));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw http.ClientException(
        'Sony BRAVIA $method respondeu HTTP ${response.statusCode}. Confira IP Control e a PSK.',
      );
    }
    final decoded = _decodeJson(response.body);
    final errors = decoded['error'];
    if (errors != null) {
      throw StateError('Sony BRAVIA rejeitou $method: $errors');
    }
    return decoded;
  }

  Map<String, dynamic> _decodeJson(String body) {
    final decoded = http.Response(body, 200).body;
    final value = _tryDecode(decoded);
    if (value is! Map<String, dynamic>) {
      throw const FormatException('Resposta JSON inválida da TV Sony BRAVIA.');
    }
    return value;
  }

  Object? _tryDecode(String body) {
    try {
      return _jsonDecode(body);
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, dynamic>> getPowerStatus(String address, {String? psk}) =>
      _jsonCommand(
        address: address,
        service: 'system',
        method: 'getPowerStatus',
        params: const [],
        psk: psk,
      );

  Future<Map<String, dynamic>> getSystemInformation(String address, {String? psk}) =>
      _jsonCommand(
        address: address,
        service: 'system',
        method: 'getSystemInformation',
        params: const [],
        psk: psk,
      );

  Future<void> sendKey(String address, String key, {String? psk}) async {
    final code = irccCodes[key];
    if (code == null) {
      throw ArgumentError.value(key, 'key', 'Comando IRCC Sony não suportado.');
    }
    final envelope = '<?xml version="1.0" encoding="UTF-8"?>'
        '<s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/" '
        's:encodingStyle="http://schemas.xmlsoap.org/soap/encoding/">'
        '<s:Body><u:X_SendIRCC xmlns:u="urn:schemas-sony-com:service:IRCC:1">'
        '<IRCCCode>$code</IRCCCode>'
        '</u:X_SendIRCC></s:Body></s:Envelope>';
    final response = await _client.post(
      _uri('/sony/IRCC', address),
      headers: {
        ..._headers(psk, contentType: 'text/xml; charset=UTF-8'),
        'SOAPAction': '"urn:schemas-sony-com:service:IRCC:1#X_SendIRCC"',
      },
      body: envelope,
    ).timeout(const Duration(seconds: 8));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw http.ClientException(
        'Sony BRAVIA IRCC respondeu HTTP ${response.statusCode}. Confira IP Control e PSK.',
      );
    }
  }

  Future<void> volumeUp(String address, {String? psk}) =>
      sendKey(address, 'volumeUp', psk: psk);
  Future<void> volumeDown(String address, {String? psk}) =>
      sendKey(address, 'volumeDown', psk: psk);
  Future<void> mute(String address, {String? psk}) =>
      sendKey(address, 'mute', psk: psk);
  Future<void> home(String address, {String? psk}) =>
      sendKey(address, 'home', psk: psk);
  Future<void> back(String address, {String? psk}) =>
      sendKey(address, 'back', psk: psk);

  void close() => _client.close();
}
