import 'package:flutter/foundation.dart';
import '../domain/cast_device.dart';

/// Shared receiver activity state used by the browser toolbar and device flow.
/// A green indicator is shown only after a protocol session is established
/// (LG webOS pairing / DLNA playback confirmation / Google Cast session).
class TvConnectionStatus {
  TvConnectionStatus._();

  static final ValueNotifier<String?> activeDevice = ValueNotifier<String?>(null);
  static final ValueNotifier<String?> activeProtocol = ValueNotifier<String?>(null);
  static final ValueNotifier<CastDevice?> activeReceiver = ValueNotifier<CastDevice?>(null);
  static final ValueNotifier<CastDevice?> selectedReceiver = ValueNotifier<CastDevice?>(null);

  static void connected({required String device, required String protocol, CastDevice? receiver}) {
    activeDevice.value = device;
    activeProtocol.value = protocol;
    activeReceiver.value = receiver;
  }

  static void selectReceiver(CastDevice receiver) {
    selectedReceiver.value = receiver;
  }

  static void disconnected() {
    activeDevice.value = null;
    activeProtocol.value = null;
    activeReceiver.value = null;
    selectedReceiver.value = null;
  }
}
