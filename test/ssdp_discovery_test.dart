import 'package:flutter_test/flutter_test.dart';
import 'package:webcast_pro/domain/cast_device.dart';
import 'package:webcast_pro/services/ssdp_discovery.dart';

void main() {
  group('SSDP compatible device filtering', () {
    test('accepts Chromecast advertised as a DIAL receiver', () {
      expect(
        SsdpDiscovery.compatibleDeviceName({
          'st': 'urn:dial-multiscreen-org:service:dial:1',
          'server': 'Linux/4.14.76+, UPnP/1.0, Chromecast/1.6.18',
          'usn': 'uuid:chromecast-device',
        }),
        'Chromecast',
      );
    });

    test('rejects generic router UPnP/DIAL response', () {
      expect(
        SsdpDiscovery.compatibleDeviceName({
          'st': 'urn:dial-multiscreen-org:service:dial:1',
          'server': 'vxWorks/5.5 UPnP/1.0 AC12G/1',
          'usn': 'uuid:router-device',
        }),
        isNull,
      );
    });

    test('rejects generic ssdp all responses', () {
      expect(
        SsdpDiscovery.compatibleDeviceName({
          'st': 'ssdp:all',
          'server': 'Linux UPnP/1.0',
          'usn': 'uuid:unknown-device',
        }),
        isNull,
      );
    });

    test('rejects generic media renderers without a supported vendor', () {
      expect(
        SsdpDiscovery.compatibleDeviceName({
          'st': 'urn:schemas-upnp-org:device:MediaRenderer:1',
          'server': 'Linux/4.14 UPnP/1.0',
          'usn': 'uuid:generic-renderer',
        }),
        isNull,
      );
    });

    test('recognizes Samsung media renderers', () {
      expect(
        SsdpDiscovery.compatibleDeviceName({
          'st': 'urn:schemas-upnp-org:device:MediaRenderer:1',
          'server': 'Samsung SmartTV UPnP/1.0',
          'usn': 'uuid:samsung-tv',
        }),
        'Samsung Smart TV',
      );
    });

    test('recognizes Roku ECP devices', () {
      expect(
        SsdpDiscovery.compatibleDeviceName({
          'st': 'urn:roku-com:device:ecp:1',
          'server': 'Roku/14.0',
          'usn': 'uuid:roku-device',
        }),
        'Roku',
      );
    });
  });

  group('SSDP device deduplication', () {
    test('uses one entry per IP even when multiple SSDP targets respond', () {
      const first = CastDevice(
        name: 'Chromecast',
        address: '192.168.1.106',
        port: 8008,
        protocol: 'Google Cast/DIAL',
      );
      const second = CastDevice(
        name: 'Chromecast',
        address: '192.168.1.106',
        port: 8008,
        protocol: 'UPnP MediaRenderer',
      );
      expect(
        SsdpDiscovery.deduplicationKey(first),
        SsdpDiscovery.deduplicationKey(second),
      );
    });
  });

  group('UPnP device description identification', () {
    test('extracts manufacturer and model from XML description', () {
      final details = SsdpDiscovery.parseDeviceDescription('''
        <root><device>
          <manufacturer>Philips</manufacturer>
          <modelName>55PUS8008</modelName>
          <modelDescription>Smart TV</modelDescription>
          <friendlyName>Living Room TV</friendlyName>
          <deviceType>urn:schemas-upnp-org:device:MediaRenderer:1</deviceType>
        </device></root>
      ''');
      expect(details['manufacturer'], 'Philips');
      expect(details['model'], '55PUS8008');
      expect(SsdpDiscovery.friendlyNameFromDescription(details), 'Philips Smart TV');
    });

    test('recognizes Philco by manufacturer in the UPnP description', () {
      expect(
        SsdpDiscovery.friendlyNameFromDescription({'manufacturer': 'Philco'}),
        'Philco Smart TV',
      );
    });

    test('does not classify generic renderer as a supported TV', () {
      expect(
        SsdpDiscovery.friendlyNameFromDescription({'manufacturer': 'Generic OEM'}),
        isNull,
      );
    });
  });

}
