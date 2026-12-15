import 'package:flutter_test/flutter_test.dart';
import 'package:qetaatak/models.dart';

void main() {
  test('observed drops require two real price observations and a timestamp', () {
    final base = <String,dynamic>{
      'id': 1, 'source': 'Store', 'title': 'Item', 'product_url': 'https://example.com/item',
      'currency': 'EGP', 'price': 80, 'original_price': 100,
    };
    expect(ExternalProduct.fromMap(base).hasObservedPriceDrop, isFalse);
    final observed = {...base, 'previous_price': 100, 'price_dropped_at': '2026-12-15T01:00:00Z'};
    expect(ExternalProduct.fromMap(observed).hasObservedPriceDrop, isTrue);
    expect(ExternalProduct.fromMap({...observed, 'price': 110}).hasObservedPriceDrop, isFalse);
    expect(ExternalProduct.fromMap({...observed, 'price': 0}).hasObservedPriceDrop, isFalse);
  });

  test('expiry countdown ignores expired, disabled and unknown dates', () {
    final t = DateTime.utc(2026, 12, 15);
    Coupon coupon(DateTime? end, {bool active = true}) =>
      Coupon(1,'Store','Offer','CODE',null,active,end,0,0);
    expect(coupon(t.add(const Duration(days: 3))).expiresSoon(t), isTrue);
    expect(coupon(t).expiresSoon(t), isFalse);
    expect(coupon(t.subtract(const Duration(days: 1))).expiresSoon(t), isFalse);
    expect(coupon(null).expiresSoon(t), isFalse);
    expect(coupon(t.add(const Duration(days: 8))).expiresSoon(t), isFalse);
    expect(coupon(t.add(const Duration(days: 2)), active: false).expiresSoon(t), isFalse);
  });
}
