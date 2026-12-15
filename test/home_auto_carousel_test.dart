import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qetaatak/app_state.dart';
import 'package:qetaatak/widgets/home_auto_carousel.dart';

void main() {
  testWidgets('automatically moves in both directions without wrapping or duplicates', (tester) async {
    final app = AppController();
    addTearDown(app.dispose);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(220, 600));
    await tester.pumpWidget(AppState(controller: app, child: MaterialApp(home: Scaffold(
      body: HomeAutoCarousel(itemCount: 3, cardWidth: 100, cardHeight: 80, spacing: 10,
        itemBuilder: (_, i) => Text('Card $i')),
    ))));
    final scroll = tester.widget<ListView>(find.byType(ListView)).controller!;
    expect(scroll.offset, 0);
    await tester.pump(const Duration(seconds: 4));
    await tester.pump(const Duration(milliseconds: 550));
    expect(scroll.offset, closeTo(scroll.position.maxScrollExtent, 1));
    await tester.pump(const Duration(seconds: 4));
    await tester.pump(const Duration(milliseconds: 550));
    expect(scroll.offset, closeTo(0, 1));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('RTL reduced motion keeps arrows usable without autoplay', (tester) async {
    final app = AppController();
    addTearDown(app.dispose);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(320, 600));
    await tester.pumpWidget(AppState(controller: app, child: MaterialApp(home:
      MediaQuery(data: const MediaQueryData(size: Size(320, 600), disableAnimations: true),
        child: Directionality(textDirection: TextDirection.rtl, child: Scaffold(
          body: HomeAutoCarousel(itemCount: 6, cardWidth: 100, cardHeight: 80, spacing: 10,
            itemBuilder: (_, i) => Text('Card $i')),
    ))))));
    final scroll = tester.widget<ListView>(find.byType(ListView)).controller!;
    await tester.pump(const Duration(seconds: 8));
    expect(scroll.offset, 0);
    expect(find.byIcon(Icons.pause), findsNothing);
    await tester.tap(find.byIcon(Icons.chevron_left));
    await tester.pump();
    expect(scroll.offset, greaterThan(0));
    await tester.tap(find.byIcon(Icons.chevron_right));
    await tester.pump();
    expect(scroll.offset, 0);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
