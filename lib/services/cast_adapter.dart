import '../domain/cast_device.dart';

abstract interface class CastAdapter {
  String get protocol;
  Future<void> play(CastDevice device, Uri media, {String? mimeType});
  Future<void> stop(CastDevice device);
}

/// Implementar com o SDK oficial Google Cast no módulo Android.
class GoogleCastAdapter implements CastAdapter {
  @override
  String get protocol => 'Google Cast';

  @override
  Future<void> play(CastDevice device, Uri media, {String? mimeType}) =>
      Future.error(UnsupportedError('Google Cast SDK ainda não foi integrado.'));

  @override
  Future<void> stop(CastDevice device) =>
      Future.error(UnsupportedError('Google Cast SDK ainda não foi integrado.'));
}
