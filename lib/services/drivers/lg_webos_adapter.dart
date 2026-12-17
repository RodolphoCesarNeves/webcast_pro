import 'package:shared_preferences/shared_preferences.dart';
import 'package:webos_remote/webos_remote.dart';

class PreferencesClientKeyStore implements ClientKeyStore {
  static const _prefix = 'webcast_lg_webos_client_key_';

  @override
  Future<String?> getKey(String deviceId) async {
    final preferences = await SharedPreferences.getInstance();
    return preferences.getString('$_prefix$deviceId');
  }

  @override
  Future<void> saveKey(String deviceId, String key) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString('$_prefix$deviceId', key);
  }

  @override
  Future<void> deleteKey(String deviceId) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.remove('$_prefix$deviceId');
  }
}

/// LG webOS SSAP driver. The TV asks the user to approve pairing on first use.
/// Legacy LG NetCast models fall back to the shared DLNA AVTransport driver.
class LgWebOsAdapter {
  LgWebOsAdapter({ClientKeyStore? keyStore})
      : _keyStore = keyStore ?? PreferencesClientKeyStore();

  final ClientKeyStore _keyStore;
  WebOSRemote? _remote;

  bool get isConnected => _remote?.isConnected ?? false;

  Future<void> connect(
    String ip, {
    void Function(PairingState state)? onPairingState,
  }) async {
    await disconnect();
    final remote = WebOSRemote.fromIp(ip, keyStore: _keyStore);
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
