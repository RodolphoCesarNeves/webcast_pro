import 'package:flutter_test/flutter_test.dart';
import 'package:webcast_pro/services/tv_connection_status.dart';

void main() {
  group('TvConnectionStatus', () {
    tearDown(TvConnectionStatus.disconnected);

    test('publishes connected receiver and protocol', () {
      TvConnectionStatus.connected(device: 'LG webOS', protocol: 'DLNA');
      expect(TvConnectionStatus.activeDevice.value, 'LG webOS');
      expect(TvConnectionStatus.activeProtocol.value, 'DLNA');
    });

    test('clears receiver status on disconnect', () {
      TvConnectionStatus.connected(device: 'LG webOS', protocol: 'LG webOS');
      TvConnectionStatus.disconnected();
      expect(TvConnectionStatus.activeDevice.value, isNull);
      expect(TvConnectionStatus.activeProtocol.value, isNull);
    });
  });
}
