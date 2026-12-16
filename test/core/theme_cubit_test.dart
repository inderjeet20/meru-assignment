import 'package:contacts_manager/core/theme/theme_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('the chosen theme survives a restart', () async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();

    await ThemeCubit(preferences).cycle();

    expect(ThemeCubit(preferences).state, ThemeMode.light);
  });
}
