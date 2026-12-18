import 'package:flutter_test/flutter_test.dart';
import 'package:webcast_pro/services/drivers/dlna_adapter.dart';
import 'package:webcast_pro/domain/cast_device.dart';

void main() {
  group('DLNA receiver capability detection', () {
    final adapter = DlnaAdapter();
    test('does not classify a Cast/DIAL receiver as a DLNA renderer', () {
      const device = CastDevice(
        name: 'Android TV',
        address: '192.168.1.30',
        port: 8008,
        protocol: 'DIAL',
        location: null,
        supportedProtocols: ['googleCast', 'dial'],
      );
      expect(adapter.supports(device), isFalse);
      adapter.close();
    });
    test('accepts an advertised UPnP MediaRenderer', () {
      const device = CastDevice(
        name: 'Smart TV',
        address: '192.168.1.31',
        port: 1400,
        protocol: 'UPnP MediaRenderer',
      );
      expect(adapter.supports(device), isTrue);
      adapter.close();
    });
  });

  group('DLNA AVTransport description parsing', () {
    const xml = '''
      <root><device>
        <serviceList>
          <service>
            <serviceType>urn:schemas-upnp-org:service:ContentDirectory:1</serviceType>
            <controlURL>/ctl/ContentDir</controlURL>
          </service>
          <service>
            <serviceType>urn:schemas-upnp-org:service:AVTransport:1</serviceType>
            <controlURL>/upnp/control/AVTransport</controlURL>
          </service>
        </serviceList>
      </device></root>
    ''';

    test('resolves AVTransport control URL against device description', () {
      final url = DlnaAdapter.resolveAvTransportControlUrl(
        Uri.parse('http://192.168.1.20:1400/xml/device.xml'),
        xml,
      );
      expect(url.toString(), 'http://192.168.1.20:1400/upnp/control/AVTransport');
    });

    test('returns null when AVTransport is not advertised', () {
      expect(
        DlnaAdapter.resolveAvTransportControlUrl(
          Uri.parse('http://192.168.1.20/device.xml'),
          '<root><serviceType>urn:example:other:1</serviceType></root>',
        ),
        isNull,
      );
    });

    test('builds DIDL-Lite metadata and escapes title and URL', () {
      final metadata = DlnaAdapter.buildDidlMetadata(
        Uri.parse('https://cdn.example/video.mp4?token=a&part=b'),
        title: 'Filme & Série',
      );
      expect(metadata, contains('Filme &amp; Série'));
      expect(metadata, contains('video/mp4'));
      expect(metadata, contains('token=a&amp;part=b'));
    });

    test('uses detected MIME type in DIDL-Lite metadata', () {
      final metadata = DlnaAdapter.buildDidlMetadata(
        Uri.parse('https://cdn.example/stream?id=42'),
        mimeType: 'video/webm; codecs=vp9',
      );
      expect(metadata, contains('http-get:*:video/webm:*'));
    });

    test('parses renderer playback state', () {
      expect(DlnaAdapter.parseTransportState('<CurrentTransportState>PLAYING</CurrentTransportState>'), 'PLAYING');
      expect(DlnaAdapter.parseTransportState('<u:CurrentTransportState>TRANSITIONING</u:CurrentTransportState>'), 'TRANSITIONING');
      expect(DlnaAdapter.parseTransportState('<CurrentTransportState>STOPPED</CurrentTransportState>'), 'STOPPED');
      expect(DlnaAdapter.parseTransportState('<root/>'), isNull);
    });

    test('requires two consecutive PLAYING states for stable playback', () {
      expect(DlnaAdapter.hasStablePlayback(['TRANSITIONING', 'PLAYING']), isFalse);
      expect(DlnaAdapter.hasStablePlayback(['PLAYING', 'STOPPED']), isFalse);
      expect(DlnaAdapter.hasStablePlayback(['PLAYING', 'PLAYING']), isTrue);
      expect(DlnaAdapter.hasStablePlayback(['playing', 'playing']), isTrue);
    });

    test('supports absolute control URLs', () {
      final url = DlnaAdapter.resolveAvTransportControlUrl(
        Uri.parse('http://192.168.1.20/device.xml'),
        '<service><serviceType>urn:schemas-upnp-org:service:AVTransport:1</serviceType>'
        '<controlURL>http://192.168.1.21:8000/av</controlURL></service>',
      );
      expect(url.toString(), 'http://192.168.1.21:8000/av');
    });
  });
}
