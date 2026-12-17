import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:webcast_pro/services/drivers/sony_bravia_adapter.dart';

void main() {
  group('Sony BRAVIA IP Control driver', () {
    test('sends JSON-RPC power status with configured PSK', () async {
      http.Request? captured;
      final client = MockClient((request) async {
        captured = request;
        return http.Response(
          jsonEncode({'result': [{'status': 'active'}], 'id': 1}),
          200,
        );
      });
      final adapter = SonyBraviaAdapter(client: client);
      final result = await adapter.getPowerStatus('192.168.1.50', psk: 'test-psk');

      expect(result['result'][0]['status'], 'active');
      expect(captured!.url.path, '/sony/system');
      expect(captured!.headers['x-auth-psk'], 'test-psk');
      final body = jsonDecode(captured!.body) as Map<String, dynamic>;
      expect(body['method'], 'getPowerStatus');
      expect(body['version'], '1.0');
      adapter.close();
    });

    test('sends SOAP IRCC command with correct action and key code', () async {
      http.Request? captured;
      final client = MockClient((request) async {
        captured = request;
        return http.Response('', 200);
      });
      final adapter = SonyBraviaAdapter(client: client);
      await adapter.sendKey('192.168.1.50', 'home', psk: 'abc');

      expect(captured!.url.path, '/sony/IRCC');
      expect(captured!.headers['soapaction'],
          '"urn:schemas-sony-com:service:IRCC:1#X_SendIRCC"');
      expect(captured!.headers['x-auth-psk'], 'abc');
      expect(captured!.body, contains(SonyBraviaAdapter.irccCodes['home']!));
      adapter.close();
    });

    test('rejects unsupported IRCC key before making a request', () async {
      final client = MockClient((request) async => http.Response('', 200));
      final adapter = SonyBraviaAdapter(client: client);
      expect(
        () => adapter.sendKey('192.168.1.50', 'not-a-key'),
        throwsArgumentError,
      );
      adapter.close();
    });

    test('rejects invalid TV address', () async {
      final client = MockClient((request) async => http.Response('', 200));
      final adapter = SonyBraviaAdapter(client: client);
      expect(
        () => adapter.getPowerStatus('http://bad-address'),
        throwsArgumentError,
      );
      adapter.close();
    });
  });
}
