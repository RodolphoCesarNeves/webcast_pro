import 'package:material_ui/material_ui.dart';

ThemeData buildAppTheme() => ThemeData(
      brightness: Brightness.dark,
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xFFFFC928),
        brightness: Brightness.dark,
        surface: const Color(0xFF151923),
      ),
      scaffoldBackgroundColor: const Color(0xFF0D1118),
      appBarTheme: const AppBarTheme(
        backgroundColor: Color(0xFF111722),
        foregroundColor: Colors.white,
      ),
      useMaterial3: true,
      cardTheme: const CardThemeData(color: Color(0xFF171F2B)),
    );
