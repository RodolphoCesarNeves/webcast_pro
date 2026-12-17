import 'package:material_ui/material_ui.dart';
import 'core/theme.dart';
import 'features/browser/browser_screen.dart';

class WebCastApp extends StatelessWidget {
  const WebCastApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'WebCast Pro',
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(),
        home: const BrowserScreen(),
      );
}
