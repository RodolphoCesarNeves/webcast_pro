import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:webcast_pro/services/media_bridge_remuxer.dart';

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
}
