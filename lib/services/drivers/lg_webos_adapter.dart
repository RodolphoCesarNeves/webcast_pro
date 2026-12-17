import 'package:webos_remote/webos_remote.dart';

/// LG webOS SSAP driver. The TV asks the user to approve pairing on first use.
/// Legacy LG NetCast models fall back to the shared DLNA AVTransport driver.
class LgWebOsAdapter {
  WebOSRemote? _remote;

  bool get isConnected => _remote?.isConnected ?? false;

  Future<void> connect(
    String ip, {
    void Function(PairingState state)? onPairingState,
  }) async {
    await disconnect();
    final remote = WebOSRemote.fromIp(ip);
    await remote.connect(onPairingState: onPairingState);
    _remote = remote;
  }

  Future<void> home() async => _requireRemote().remote.home();
  Future<void> back() async => _requireRemote().remote.back();
  Future<void> volumeUp() async => _requireRemote().volume.up();
  Future<void> volumeDown() async => _requireRemote().volume.down();
  Future<void> setMuted(bool muted) async => _requireRemote().volume.mute(muted);

  Future<void> disconnect() async {
    final remote = _remote;
    _remote = null;
    await remote?.disconnect();
  }

  WebOSRemote _requireRemote() {
    final remote = _remote;
    if (remote == null || !remote.isConnected) {
      throw StateError('A TV LG webOS não está pareada/conectada.');
    }
    return remote;
  }
}
