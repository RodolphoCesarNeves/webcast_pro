import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../domain/cast_device.dart';

class SsdpDiscovery {
  /// Vendor identifiers that distinguish actual media receivers/TV platforms
  /// from generic UPnP devices such as routers and gateways.
  static const _supportedVendors = <String, String>{
    'chromecast': 'Chromecast',
    'google cast': 'Google Cast',
    'roku': 'Roku',
    'samsung': 'Samsung Smart TV',
    'webos': 'LG webOS',
    'lg electronics': 'LG Smart TV',
    'philips': 'Philips Smart TV',
    'philco': 'Philco Smart TV',
    'android tv': 'Android TV',
    'fire tv': 'Amazon Fire TV',
    'bravia': 'Sony BRAVIA',
    'sony': 'Sony Smart TV',
    'tcl': 'TCL Smart TV',
    'hisense': 'Hisense Smart TV',
    'panasonic': 'Panasonic Smart TV',
    'vizio': 'VIZIO Smart TV',
  };

  /// Returns a friendly platform name only when SSDP headers identify a
  /// supported receiver. Generic UPnP/DIAL responses are deliberately ignored.
  static String? compatibleDeviceName(Map<String, String> headers) {
    final server = headers['server'] ?? '';
    final usn = headers['usn'] ?? '';
    final st = headers['st'] ?? '';
    final identity = '$server $usn'.toLowerCase();
    final normalizedTarget = st.toLowerCase();

    // Never treat a response to ssdp:all (or a missing ST) as a TV.
    if (normalizedTarget.isEmpty || normalizedTarget == 'ssdp:all') {
      return null;
    }
    final isMediaReceiver = normalizedTarget.contains('mediarenderer') ||
        normalizedTarget.contains('dial-multiscreen') ||
        normalizedTarget.contains('ecp');
    if (!isMediaReceiver) return null;

    for (final entry in _supportedVendors.entries) {
      if (identity.contains(entry.key)) return entry.value;
    }
    return null;
  }


  static Map<String, String> parseDeviceDescription(String xml) {
    String tag(String name) => RegExp(
      '<' + name + '[^>]*>(.*?)</' + name + '>',
      caseSensitive: false,
      dotAll: true,
    ).firstMatch(xml)?.group(1)?.trim()
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>') ?? '';
    return {
      'manufacturer': tag('manufacturer'),
      'model': tag('modelName'),
      'description': tag('modelDescription'),
      'friendlyName': tag('friendlyName'),
      'deviceType': tag('deviceType'),
    };
  }

  static String? friendlyNameFromDescription(Map<String, String> details) {
    final identity = [
      details['manufacturer'] ?? '',
      details['model'] ?? '',
      details['description'] ?? '',
      details['friendlyName'] ?? '',
    ].join(' ').toLowerCase();
    for (final entry in _supportedVendors.entries) {
      if (identity.contains(entry.key)) return entry.value;
    }
    return null;
  }

  static String deduplicationKey(CastDevice device) => device.address;



  Future<void> _enrichFromDescription({
    required Uri location,
    required String address,
    required String target,
    required Map<String, CastDevice> found,
  }) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 3);
    try {
      final request = await client.getUrl(location).timeout(const Duration(seconds: 3));
      final response = await request.close().timeout(const Duration(seconds: 3));
      if (response.statusCode < 200 || response.statusCode >= 300) return;
      final xml = await response.transform(utf8.decoder).join().timeout(const Duration(seconds: 3));
      final details = parseDeviceDescription(xml);
      final name = friendlyNameFromDescription(details);
      if (name == null) return;
      final device = CastDevice(
        name: name,
        address: address,
        port: location.port,
        protocol: target.contains('dial') ? 'DIAL / UPnP' : 'UPnP MediaRenderer',
        location: location,
        manufacturer: details['manufacturer'],
        model: details['model'],
        platform: details['description'],
        supportedProtocols: const ['dlna', 'dial'],
      );
      found[deduplicationKey(device)] = device;
    } catch (_) {
      // Unknown or unreachable devices are not shown as compatible TVs.
    } finally {
      client.close(force: true);
    }
  }

  Future<List<CastDevice>> discover({
    Duration timeout = const Duration(seconds: 3),
  }) async {
    final found = <String, CastDevice>{};
    final pendingEnrichment = <Future<void>>[];
    final socket = await RawDatagramSocket.bind(
      InternetAddress.anyIPv4,
      0,
      reuseAddress: true,
    );
    try {
      socket.broadcastEnabled = true;
      socket.joinMulticast(InternetAddress('239.255.255.250'));

      // Do not send ssdp:all: gateways and unrelated UPnP devices often answer
      // it, creating false positives in the device picker.
      const targets = [
        'urn:schemas-upnp-org:device:MediaRenderer:1',
        'urn:dial-multiscreen-org:service:dial:1',
        'roku:ecp',
      ];
      for (final target in targets) {
        final request = 'M-SEARCH * HTTP/1.1\r\n'
            'HOST: 239.255.255.250:1900\r\n'
            'MAN: "ssdp:discover"\r\n'
            'MX: 2\r\n'
            'ST: $target\r\n\r\n';
        socket.send(
          utf8.encode(request),
          InternetAddress('239.255.255.250'),
          1900,
        );
      }

      final completer = Completer<void>();
      final subscription = socket.listen((event) {
        if (event != RawSocketEvent.read) return;
        final datagram = socket.receive();
        if (datagram == null) return;

        final response = utf8.decode(datagram.data, allowMalformed: true);
        final headers = <String, String>{};
        for (final line in response.split(RegExp(r'\r?\n')).skip(1)) {
          final separator = line.indexOf(':');
          if (separator > 0) {
            headers[line.substring(0, separator).trim().toLowerCase()] =
                line.substring(separator + 1).trim();
          }
        }

        final target = headers['st']?.toLowerCase() ?? '';
        final isReceiver = target.contains('mediarenderer') ||
            target.contains('dial-multiscreen') || target.contains('ecp');
        if (!isReceiver) return;
        final location = Uri.tryParse(headers['location'] ?? '');
        final address = datagram.address.address;
        final name = compatibleDeviceName(headers);
        if (name != null) {
          final device = CastDevice(
            name: name,
            address: address,
            port: location?.port ?? 80,
            protocol: target.contains('dial') ? 'DIAL' :
                target.contains('ecp') ? 'Roku ECP' : 'UPnP MediaRenderer',
            location: location,
            manufacturer: name,
            supportedProtocols: target.contains('ecp')
                ? const ['rokuEcp']
                : target.contains('dial')
                    ? const ['googleCast', 'dial', 'dlna']
                    : const ['dlna'],
          );
          found[deduplicationKey(device)] = device;
        } else if (location != null) {
          pendingEnrichment.add(_enrichFromDescription(
            location: location,
            address: address,
            target: target,
            found: found,
          ));
        }
      });

      final timer = Timer(timeout, () {
        if (!completer.isCompleted) completer.complete();
      });
      await completer.future;
      timer.cancel();
      await Future.wait(pendingEnrichment);
      await subscription.cancel();
      final devices = found.values.toList(growable: false)
        ..sort((a, b) => a.name.compareTo(b.name));
      return devices;
    } finally {
      socket.close();
    }
  }
}
