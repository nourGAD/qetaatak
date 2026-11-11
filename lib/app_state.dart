import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Holds app-wide UI state (currently: the chosen language).
class AppController extends ChangeNotifier {
  static const _key = 'locale';
  Locale _locale = const Locale('ar');
  Locale get locale => _locale;

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final code = prefs.getString(_key);
    if (code == 'ar' || code == 'en') _locale = Locale(code!);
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
