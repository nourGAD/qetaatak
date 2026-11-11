import 'package:flutter_test/flutter_test.dart';
import 'package:qetaatak/models.dart';

void main() {
  test('filter counts active filters', () {
    final f = ListingFilter(categoryId: 1, condition: 'used');
    expect(f.activeCount, 2);
    expect(f.copy().condition, 'used');
  });
}
