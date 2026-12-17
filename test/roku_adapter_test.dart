import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:webcast_pro/domain/cast_device.dart';
import 'package:webcast_pro/services/roku_adapter.dart';

void main() {
  const device = CastDevice(
    name: 'Roku Test',
    address: '192.168.1.25',
    port: 80,
    protocol: 'SSDP/DIAL',
  );

  group('RokuAdapter', () {
    test('launch sends POST to ECP launch endpoint', () async {
      http.Request? captured;
      final client = MockClient((request) async {
        captured = request;
        return http.Response('', 200);
      });
      final adapter = RokuAdapter(client: client);
      addTearDown(adapter.close);

      await adapter.launch(device, '12345');

      expect(captured, isNotNull);
      expect(captured!.method, 'POST');
      expect(captured!.url.host, device.address);
      expect(captured!.url.port, 8060);
      expect(captured!.url.path, '/launch/12345');
    });

    test('rejects empty or path-like app identifiers', () async {
      final adapter = RokuAdapter(
        client: MockClient((_) async => http.Response('', 200)),
      );
      addTearDown(adapter.close);

      await expectLater(adapter.launch(device, ''), throwsArgumentError);
      await expectLater(adapter.launch(device, '../other'), throwsArgumentError);
    });

    test('playVideo sends encoded media URL to ECP input', () async {
      http.Request? captured;
      final client = MockClient((request) async {
        captured = request;
        return http.Response('', 200);
      });
      final adapter = RokuAdapter(client: client);
      addTearDown(adapter.close);

      final media = Uri.parse('https://cdn.example/video.mp4?token=abc');
      await adapter.playVideo(device, media, title: 'Demo');

      expect(captured!.method, 'POST');
      expect(captured!.url.path, '/input');
      expect(captured!.url.queryParameters['url'], media.toString());
      expect(captured!.url.queryParameters['mediaType'], 'movie');
      expect(captured!.url.queryParameters['title'], 'Demo');
    });

    test('rejects non HTTP media URLs without sending a request', () async {
      final adapter = RokuAdapter(
        client: MockClient((_) async => http.Response('', 200)),
      );
      addTearDown(adapter.close);

      await expectLater(
        adapter.playVideo(device, Uri.parse('file:///video.mp4')),
        throwsArgumentError,
      );
    });

    test('surfaces non-success ECP responses', () async {
      final adapter = RokuAdapter(
        client: MockClient((_) async => http.Response('failed', 500)),
      );
      addTearDown(adapter.close);

      await expectLater(
        adapter.launch(device, '12345'),
        throwsA(isA<http.ClientException>()),
      );
    });
  });
}
