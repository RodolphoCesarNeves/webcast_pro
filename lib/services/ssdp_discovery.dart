import 'dart:async';
import 'dart:convert';
import 'dart:io';
import '../domain/cast_device.dart';

class SsdpDiscovery {
  Future<List<CastDevice>> discover({
    Duration timeout = const Duration(seconds: 3),
  }) async {
    final found = <String, CastDevice>{};
    final socket = await RawDatagramSocket.bind(
      InternetAddress.anyIPv4,
      0,
      reuseAddress: true,
    );
    try {
      socket.broadcastEnabled = true;
      socket.joinMulticast(InternetAddress('239.255.255.250'));

      const targets = [
        'urn:schemas-upnp-org:device:MediaRenderer:1',
        'urn:dial-multiscreen-org:service:dial:1',
        'ssdp:all',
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
        for (final line in response.split('\r\n').skip(1)) {
          final separator = line.indexOf(':');
          if (separator > 0) {
            headers[line.substring(0, separator).toLowerCase()] =
                line.substring(separator + 1).trim();
          }
        }
        final location = Uri.tryParse(headers['location'] ?? '');
        final identity = headers['usn'] ??
            headers['location'] ??
            datagram.address.address;
        found[identity] = CastDevice(
          name: headers['server'] ?? headers['usn'] ?? 'Dispositivo UPnP',
          address: datagram.address.address,
          port: location?.port ?? 80,
          protocol: 'SSDP/DIAL',
          location: location,
        );
      });
      final timer = Timer(timeout, () {
        if (!completer.isCompleted) completer.complete();
      });
      await completer.future;
      timer.cancel();
      await subscription.cancel();
      return found.values.toList(growable: false);
    } finally {
      socket.close();
    }
  }
}
