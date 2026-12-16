import 'package:material_ui/material_ui.dart';

ThemeData appTheme(Brightness brightness) => ThemeData(
  colorScheme: ColorScheme.fromSeed(
    seedColor: const Color(0xFF2563EB),
    brightness: brightness,
  ),
  inputDecorationTheme: const InputDecorationThemeData(
    border: OutlineInputBorder(),
  ),
);
