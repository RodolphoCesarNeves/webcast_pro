import 'dart:async';
import 'dart:convert';
import 'dart:io';
import '../domain/cast_device.dart';

class SsdpDiscovery {
  Future<List<CastDevice>> discover({Duration timeout = const Duration(seconds: 3)}) async {
    final found = <String, CastDevice>{};
    RawDatagramSocket? socket;
    try {
      socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0,
          reuseAddress: true, reusePort: false);
      socket.broadcastEnabled = true;
      socket.joinMulticast(InternetAddress('239.255.255.250'));
      const targets = [
        'urn:schemas-upnp-org:device:MediaRenderer:1',
        'urn:dial-multiscreen-org:service:dial:1',
        'ssdp:all',
      ];
      for (final target in targets) {
        final request = 'M-SEARCH * HTTP/1.1\\r\\n'
            'HOST: 239.255.255.250:1900\\r\\n'
            'MAN: "ssdp:discover"\\r\\n'
            'MX: 2\\r\\n'
            'ST: $target\\r\\n\\r\\n';
        socket.send(utf8.encode(request), InternetAddress('239.255.255.250'), 1900);
      }
      final activeSocket = socket;
      final completer = Completer<void>();
      final sub = activeSocket.listen((event) {
        if (event != RawSocketEvent.read) return;
        final datagram = activeSocket.receive();
        if (datagram == null) return;
        final response = utf8.decode(datagram.data, allowMalformed: true);
        final headers = <String, String>{};
        for (final line in response.split('\\r\\n').skip(1)) {
          final i = line.indexOf(':');
          if (i > 0) headers[line.substring(0, i).toLowerCase()] = line.substring(i + 1).trim();
        }
        final usn = headers['usn'] ?? headers['location'] ?? datagram.address.address;
        final location = Uri.tryParse(headers['location'] ?? '');
        final address = datagram.address.address;
        final port = location?.port ?? 80;
        found[usn] = CastDevice(
          name: headers['server'] ?? headers['usn'] ?? 'Dispositivo UPnP',
          address: address,
          port: port,
          protocol: 'SSDP/DIAL',
          location: location,
        );
      });
      final timer = Timer(timeout, () {
        if (!completer.isCompleted) completer.complete();
      });
      await completer.future;
      timer.cancel();
      await sub.cancel();
    } finally {
      socket?.close();
    }
    return found.values.toList();
  }
}
