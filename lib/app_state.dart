import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Holds app-wide UI state (currently: the chosen language).
class AppController extends ChangeNotifier {
  static const _key = 'locale';
  Locale _locale = const Locale('ar');
  Locale get locale => _locale;
  ThemeMode _themeMode = ThemeMode.light;
  ThemeMode get themeMode => _themeMode;

  Future<void> setThemeMode(ThemeMode mode) async {
    if (mode == _themeMode) return;
    _themeMode = mode;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('theme_mode', mode.name);
  }

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    _themeMode = ThemeMode.values.firstWhere((m) => m.name == prefs.getString('theme_mode'), orElse: () => ThemeMode.light);
    final code = prefs.getString(_key);
    if (code == 'ar' || code == 'en') {
      _locale = Locale(code!);
    } else {
      // First start: Arabic for Arabic phones and for phones in Egypt / the Arab world (many Egyptians
      // keep their phone in English); English for everyone else.
      final device = WidgetsBinding.instance.platformDispatcher.locale;
      const arab = {'EG', 'SA', 'AE', 'KW', 'QA', 'BH', 'OM', 'JO', 'LB', 'IQ', 'SY', 'PS', 'LY', 'SD', 'YE', 'MA', 'DZ', 'TN'};
      final offset = DateTime.now().timeZoneOffset.inMinutes;
      final arabTime = offset >= 120 && offset <= 240; // Egypt, the Gulf
      _locale = Locale(device.languageCode == 'ar' || arab.contains(device.countryCode) || arabTime ? 'ar' : 'en');
    }
  }

  Future<void> setLocale(Locale l) async {
    if (l == _locale) return;
    _locale = l;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, l.languageCode);
  }

  void toggle() => setLocale(Locale(_locale.languageCode == 'ar' ? 'en' : 'ar'));
}

class AppState extends InheritedNotifier<AppController> {
  const AppState({super.key, required AppController controller, required super.child})
      : super(notifier: controller);

  static AppController of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppState>()!.notifier!;
}
