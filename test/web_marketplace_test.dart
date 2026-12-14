import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qetaatak/app_state.dart';
import 'package:qetaatak/screens/web_marketplace.dart';

void main() {
  testWidgets('official logo stays physically left in RTL and LTR at phone and desktop widths', (tester) async {
    final controller = AppController();
    addTearDown(controller.dispose);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    for (final width in [390.0, 1440.0]) {
      await tester.binding.setSurfaceSize(Size(width, 840));
      for (final direction in [TextDirection.rtl, TextDirection.ltr]) {
        await tester.pumpWidget(AppState(controller: controller, child: MaterialApp(
          home: Directionality(textDirection: direction, child: Scaffold(
            appBar: PreferredSize(preferredSize: const Size.fromHeight(70),
              child: WebMarketplaceHeader(selected: 0, onSelect: (_) {})),
          )),
        )));
        await tester.pump();
        final logo = find.byType(Image).first;
        expect(tester.getTopLeft(logo).dx, lessThan(80));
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
    await tester.pumpWidget(AppState(controller: controller, child: MaterialApp(
      home: MediaQuery(data: const MediaQueryData(size: Size(390, 840), disableAnimations: true),
        child: Scaffold(bottomNavigationBar: WebDownloadBadge(onClose: () => closed = true))),
    )));
    expect(find.text('Google Play'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.close));
    expect(closed, isTrue);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
