import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qetaatak/app_state.dart';
import 'package:qetaatak/models.dart';
import 'package:qetaatak/screens/deals_screen.dart';

void main() {
  test('foreign copy stays available in other countries without changing the code', () {
    final coupon = Coupon.fromMap({'id': 20, 'title':'Скидка', 'store':'Shop', 'code':'SAVE','region':'EG'});
    expect(coupon.worksIn('EG'), isFalse);
    expect(coupon.code, 'SAVE');
    expect(coupon.active, isTrue);
    expect(coupon.countries, ['EG']);
  });
  test('flash deals show the rounded original discount', () {
    final p = ExternalProduct.fromMap({'id':11,'source':'Jumia','title':'TV','provider':'auto-deals:offers_sheet',
      'product_url':'https://jmia.io/test','price':677,'previous_price':700,'original_price':1292,
      'flash_sale':true,'expires_at':'2020-01-01T00:00:00Z'});
    expect(p.savingsPercent,48);
    expect(p.flashSale && p.expired,isTrue);
  });
  test('only explicitly listed countries count as local coupons', () {
    Coupon fromRegion(String? region) => Coupon.fromMap({
      'id': 1, 'store': 'Store', 'title': 'Offer', 'region': region,
    });
    for (final region in [null, '', ' ', 'WW', 'RU', 'SA,AE', '123', 'global']) {
      expect(fromRegion(region).worksIn('EG'), isFalse, reason: '$region');
    }
    expect(fromRegion(' eg , SA,EG ').worksIn('EG'), isTrue);
    expect(fromRegion('EG,SA').worksIn('SA'), isTrue);
    expect(fromRegion('EG,SA').worksIn('AE'), isFalse);
    expect(fromRegion('EG').worksIn('eg'), isTrue);
    final coupons = [fromRegion(null), fromRegion('EG'), fromRegion('SA'), fromRegion('EG,SA')];
    expect(coupons.where((c) => c.worksIn('EG')).length, 2);
    expect(coupons.where((c) => !c.worksIn('EG')).length, 2);
  });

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
