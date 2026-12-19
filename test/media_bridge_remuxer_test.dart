import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:webcast_pro/services/media_bridge_remuxer.dart';
import 'package:webcast_pro/domain/cast_device.dart';
import 'package:webcast_pro/services/tv_connection_status.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('rejects empty track list', () async {
    await expectLater(MediaBridgeRemuxer().remux(const <File>[]), throwsArgumentError);
  });
  test('rejects missing track before native invocation', () async {
    final dir = await Directory.systemTemp.createTemp('webcast-remux-');
    try { await expectLater(MediaBridgeRemuxer().remux([File('${dir.path}/missing.mp4')]), throwsA(isA<FormatException>())); }
    finally { await dir.delete(recursive: true); }
  });
  test('retains and clears the active DLNA receiver', () {
    final receiver = CastDevice(name: 'Living Room TV', address: '192.168.1.50', port: 1400,
      protocol: 'upnp:rootdevice', location: Uri.parse('http://192.168.1.50:1400/device.xml'));
    TvConnectionStatus.selectReceiver(receiver);
    expect(TvConnectionStatus.selectedReceiver.value?.address, receiver.address);
    TvConnectionStatus.connected(device: receiver.name, protocol: 'DLNA', receiver: receiver);
    expect(TvConnectionStatus.activeReceiver.value?.address, receiver.address);
    expect(TvConnectionStatus.activeProtocol.value, 'DLNA');
    TvConnectionStatus.disconnected();
    expect(TvConnectionStatus.activeReceiver.value, isNull);
    expect(TvConnectionStatus.selectedReceiver.value, isNull);
  });
}
