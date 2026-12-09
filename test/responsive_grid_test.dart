import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qetaatak/widgets.dart';

void main() {
  test('listing grid adapts to desktop widths', () {
    expect(listingGridDelegate, isA<SliverGridDelegateWithMaxCrossAxisExtent>());
  });
}
