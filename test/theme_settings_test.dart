import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:qetaatak/app_state.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('appearance persists independently of language', () async {
    SharedPreferences.setMockInitialValues({'locale': 'en'});
    final c = AppController();
    await c.load();
    expect(c.themeMode, ThemeMode.light);
    expect(c.locale.languageCode, 'en');
    await c.setThemeMode(ThemeMode.dark);
    final restored = AppController();
    await restored.load();
    expect(restored.themeMode, ThemeMode.dark);
    expect(restored.locale.languageCode, 'en');
    await restored.setThemeMode(ThemeMode.system);
    final system = AppController();
    await system.load();
    expect(system.themeMode, ThemeMode.system);
    c.dispose(); restored.dispose(); system.dispose();
  });
}
