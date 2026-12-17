import 'package:flutter_chrome_cast/cast_context.dart';
import 'package:flutter_chrome_cast/discovery.dart';
import 'package:flutter_chrome_cast/entities.dart';
import 'package:flutter_chrome_cast/enums.dart';
import 'package:flutter_chrome_cast/media.dart';
import 'package:flutter_chrome_cast/session.dart';
import 'package:flutter_chrome_cast/models/android/android.dart';

/// Official Google Cast Sender SDK bridge for Android.
class GoogleCastSenderAdapter {
  Stream<List<GoogleCastDevice>> get devices =>
      GoogleCastDiscoveryManager.instance.devicesStream;

  Stream<GoogleCastSession?> get sessions =>
      GoogleCastSessionManager.instance.currentSessionStream;

  bool get isConnected =>
      GoogleCastSessionManager.instance.connectionState ==
      GoogleCastConnectState.connected;

  Future<void> connect(GoogleCastDevice device) =>
      GoogleCastSessionManager.instance.startSessionWithDevice(device);

  Future<void> play(Uri media, {String? title, String? contentType}) async {
    if (!const ['http', 'https'].contains(media.scheme) || media.host.isEmpty) {
      throw ArgumentError.value(media, 'media', 'A mídia precisa usar HTTP ou HTTPS.');
    }
    final path = media.path.toLowerCase();
    final mime = contentType ??
        (path.endsWith('.m3u8')
            ? 'application/x-mpegURL'
            : path.endsWith('.mpd')
                ? 'application/dash+xml'
                : path.endsWith('.webm')
                    ? 'video/webm'
                    : 'video/mp4');
    await GoogleCastRemoteMediaClient.instance.loadMedia(
      GoogleCastMediaInformationAndroid(
        contentId: media.toString(),
        streamType: CastMediaStreamType.buffered,
        contentUrl: media,
        contentType: mime,
        metadata: GoogleCastMovieMediaMetadataAndroid(
          title: title ?? 'WebCast Pro',
          studio: 'WebCast Pro',
          releaseDate: DateTime.now(),
        ),
      ),
      autoPlay: true,
    );
  }

  Future<void> pause() => GoogleCastRemoteMediaClient.instance.pause();
  Future<void> resume() => GoogleCastRemoteMediaClient.instance.play();
  Future<void> stop() => GoogleCastRemoteMediaClient.instance.stop();
  Future<void> disconnect() =>
      GoogleCastSessionManager.instance.endSessionAndStopCasting();
}
