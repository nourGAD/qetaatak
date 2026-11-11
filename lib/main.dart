import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_state.dart';
import 'config.dart';
import 'screens/shell.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  assert(AppConfig.supabaseUrl.isNotEmpty,
      'Run with --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...');
  await Supabase.initialize(url: AppConfig.supabaseUrl, anonKey: AppConfig.supabaseAnonKey);
  final controller = AppController();
  await controller.load();
  runApp(AppState(controller: controller, child: const QetaatakApp()));
}

class QetaatakApp extends StatelessWidget {
  const QetaatakApp({super.key});

  @override
  Widget build(BuildContext context) {
    final locale = AppState.of(context).locale;
    return MaterialApp(
      title: 'قطعتك',
      debugShowCheckedModeBanner: false,
      locale: locale,
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: buildTheme(locale),
      home: const Shell(),
    );
  }
}
