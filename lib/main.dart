import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_chrome_cast/cast_context.dart';
import 'package:flutter_chrome_cast/discovery.dart';
import 'package:flutter_chrome_cast/entities.dart';
import 'package:flutter_chrome_cast/models/android/android.dart';
import 'app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (Platform.isAndroid) {
    const appId = GoogleCastDiscoveryCriteria.kDefaultApplicationId;
    await GoogleCastContext.instance.setSharedInstanceWithOptions(
      GoogleCastOptionsAndroid(
        appId: appId,
        stopCastingOnAppTerminated: false,
      ),
    );
    GoogleCastDiscoveryManager.instance.startDiscovery();
  }
  runApp(const ProviderScope(child: WebCastApp()));
}
