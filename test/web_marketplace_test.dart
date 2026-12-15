import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qetaatak/app_state.dart';
import 'package:qetaatak/screens/web_marketplace.dart';
import 'package:qetaatak/web_page_frame.dart';
import 'package:qetaatak/games/games_screen.dart';
import 'package:qetaatak/games/snake_game.dart';
import 'package:qetaatak/screens/contact_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _prodButtons = ThemeData(filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50))));

void main() {
  testWidgets('desktop frame bounds inner screen without affecting phone', (tester) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    for (final width in [390.0, 1440.0]) {
      await tester.binding.setSurfaceSize(Size(width, 840));
      await tester.pumpWidget(const MaterialApp(home: WebPageFrame(enabled: true, maxWidth: 820,
        child: Scaffold(body: SizedBox.expand(key: ValueKey('frame-body'))))));
      await tester.pump();
      expect(tester.getSize(find.byKey(const ValueKey('frame-body'))).width, inInclusiveRange(width < 700 ? 390 : 818, width < 700 ? 390 : 820));
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('all classic and new games are present in unified menu', (tester) async {
    final controller = AppController();
    addTearDown(controller.dispose);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(1100, 1000));
    await tester.pumpWidget(AppState(controller: controller, child: const MaterialApp(home: GamesScreen())));
    await tester.pump();
    expect(find.text('الألعاب الكلاسيكية'), findsNothing);
    expect(find.text('التعبان'), findsOneWidget);
    expect(find.text('شطرنج'), findsOneWidget);
    expect(find.text('الألعاب الجديدة'), findsNothing);
    expect(find.text('سباق الطريق'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('بولينج'), 350);
    expect(find.text('بولينج'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('guest can start the classic game without signing in', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final controller = AppController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(AppState(controller: controller, child: const MaterialApp(home: GamesScreen())));
    await tester.tap(find.text('التعبان'));
    await tester.pumpAndSettle();
    expect(find.byType(SnakeGame), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('contact layout adapts to desktop and phone', (tester) async {
    final controller = AppController();
    addTearDown(controller.dispose);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    for (final width in [390.0, 1040.0]) {
      await tester.binding.setSurfaceSize(Size(width, 900));
      await tester.pumpWidget(AppState(controller: controller, child: MaterialApp(theme: _prodButtons, home: const ContactScreen())));
      await tester.pumpAndSettle();
      final support = find.text(Contacts.pretty(Contacts.support));
      final developer = find.text(Contacts.pretty(Contacts.developer));
      expect(support, findsOneWidget);
      expect(developer, findsOneWidget);
      if (width > 700) {
        expect((tester.getCenter(support).dy - tester.getCenter(developer).dy).abs(), lessThan(100));
      } else {
        expect(tester.getCenter(developer).dy, greaterThan(tester.getCenter(support).dy));
      }
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('official logo anchors left in Arabic and right in English at phone and desktop widths', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final controller = AppController();
    addTearDown(controller.dispose);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    for (final width in [390.0, 1440.0]) {
      await tester.binding.setSurfaceSize(Size(width, 840));
      for (final direction in [TextDirection.rtl, TextDirection.ltr]) {
        final arabic = direction == TextDirection.rtl;
        await controller.setLocale(Locale(arabic ? 'ar' : 'en'));
        await tester.pumpWidget(AppState(controller: controller, child: MaterialApp(theme: _prodButtons,
          home: MediaQuery(data: MediaQueryData(size: Size(width, 840)), child: Directionality(textDirection: direction, child: Scaffold(
            appBar: PreferredSize(preferredSize: const Size.fromHeight(70),
              child: WebMarketplaceHeader(selected: 0, onSelect: (_) {})),
          ))),
        )));
        await tester.pump();
        final logo = find.byType(Image).first;
        final header = tester.getRect(find.byType(WebMarketplaceHeader));
        final logoRect = tester.getRect(logo);
        if (arabic) {
          expect(logoRect.left - header.left, lessThan(80));
        } else {
          expect(header.right - logoRect.right, lessThan(80));
        }
        if (width > 1260) {
          final home = tester.getCenter(find.text(arabic ? 'الرئيسية' : 'Home')).dx;
          final compare = tester.getCenter(find.text(arabic ? 'قارن الأسعار' : 'Compare prices')).dx;
          expect(direction == TextDirection.rtl ? home > compare : home < compare, isTrue);
          expect(arabic ? home > logoRect.right : home < logoRect.left, isTrue);
        }
        expect(tester.takeException(), isNull);
      }
    }
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('mobile download badge is dismissible with reduced motion', (tester) async {
    final controller = AppController();
    addTearDown(controller.dispose);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(390, 840));
    var closed = false;
    await tester.pumpWidget(AppState(controller: controller, child: MaterialApp(theme: _prodButtons,
      home: MediaQuery(data: const MediaQueryData(size: Size(390, 840), disableAnimations: true),
        child: Scaffold(body: const SizedBox.expand(key: ValueKey('marketplace-body')), bottomNavigationBar: WebDownloadBadge(onClose: () => closed = true))),
    )));
    expect(find.text('Google Play'), findsOneWidget);
    expect(tester.getSize(find.byKey(const ValueKey('marketplace-body'))).height, greaterThan(650));
    expect(tester.getSize(find.byType(WebDownloadBadge)).height, lessThan(120));
    await tester.tap(find.byIcon(Icons.close));
    expect(closed, isTrue);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
