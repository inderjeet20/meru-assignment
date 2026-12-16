import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ThemeCubit extends Cubit<ThemeMode> {
  ThemeCubit(this._preferences) : super(_read(_preferences));

  static const _key = 'theme_mode';
  final SharedPreferences _preferences;

  static ThemeMode _read(SharedPreferences preferences) =>
      ThemeMode.values.asNameMap()[preferences.getString(_key)] ??
      ThemeMode.system;

  /// System, then light, then dark.
  Future<void> cycle() async {
    final next = ThemeMode.values[(state.index + 1) % ThemeMode.values.length];
    emit(next);
    await _preferences.setString(_key, next.name);
  }
}
