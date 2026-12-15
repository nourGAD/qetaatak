import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qetaatak/app_state.dart';
import 'package:qetaatak/widgets.dart';

void main() {
  test('illustrations match item titles rather than unrelated products', () {
    expect(productIllustrationIcon('Lamsa Robot'), Icons.precision_manufacturing_outlined);
    expect(productIllustrationIcon('مركب للبيع'), Icons.directions_boat_outlined);
    expect(productIllustrationIcon('iPhone 15'), Icons.smartphone);
    expect(productIllustrationIcon('Unknown item'), Icons.inventory_2_outlined);
  });

  testWidgets('missing and invalid photos have a labelled local illustration', (tester) async {
    final controller = AppController();
    addTearDown(controller.dispose);
    for (final url in [null, '', 'http://invalid.example/photo.jpg']) {
      await tester.pumpWidget(AppState(controller: controller, child: MaterialApp(home: Scaffold(
        body: SizedBox(width: 220, height: 150, child: ProductPhoto(url, title: 'Lamsa Robot')),
      ))));
      expect(find.byIcon(Icons.precision_manufacturing_outlined), findsOneWidget);
      expect(find.text('صورة توضيحية'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
