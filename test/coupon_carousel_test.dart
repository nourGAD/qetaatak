import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qetaatak/app_state.dart';
import 'package:qetaatak/models.dart';
import 'package:qetaatak/screens/deals_screen.dart';

void main() {
  final coupons = List.generate(7, (i) =>
    Coupon(i + 1, 'Store ${i+1}', 'Example offer ${i+1}', 'EXAMPLE${i+1}',
      'https://example.com/deals', true, null, 0, 0));

  testWidgets('coupon rail starts at the newest card and scrolls automatically', (tester) async {
    final app = AppController();
    addTearDown(app.dispose);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(390, 800));
    await tester.pumpWidget(AppState(controller: app, child: MaterialApp(home:
      Scaffold(body: CouponCarousel(coupons: coupons)))));
    final scroll = tester.widget<ListView>(find.byType(ListView)).controller!;
    expect(scroll.offset, 0);
    expect(find.text('EXAMPLE1'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pump(const Duration(milliseconds: 600));
    expect(scroll.offset, greaterThan(0));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('RTL desktop and mobile fit; reduced motion disables autoplay', (tester) async {
    final app = AppController();
    addTearDown(app.dispose);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    for (final width in [320.0, 1440.0]) {
      await tester.binding.setSurfaceSize(Size(width, 800));
      await tester.pumpWidget(AppState(controller: app, child: MaterialApp(home:
        MediaQuery(data: MediaQueryData(size: Size(width, 800), disableAnimations: true),
          child: Directionality(textDirection: TextDirection.rtl,
            child: Scaffold(body: CouponCarousel(coupons: coupons)))))));
      final scroll = tester.widget<ListView>(find.byType(ListView)).controller!;
      expect(scroll.offset, 0);
      await tester.pump(const Duration(seconds: 6));
      expect(scroll.offset, 0);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });
}
