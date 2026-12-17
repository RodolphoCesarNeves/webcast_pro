import '../../domain/cast_device.dart';

abstract interface class TvCastDriver {
  String get id;
  bool supports(CastDevice device);
  Future<void> connect(CastDevice device);
  Future<void> play(CastDevice device, Uri media, {String? title});
  Future<void> pause(CastDevice device);
  Future<void> stop(CastDevice device);
  Future<void> disconnect(CastDevice device);
}
