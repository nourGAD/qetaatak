import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qetaatak/app_state.dart';
import 'package:qetaatak/screens/development_services_screen.dart';

void main() {
  testWidgets('home banner advances automatically and can be paused', (tester) async {
    await tester.pumpWidget(AppState(
      controller: AppController(),
      child: const MaterialApp(home: Scaffold(body: DevelopmentServicesBanner(animated: true))),
    ));
    expect(find.text('1 / 8'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.text('PDF Toolkit'), findsOneWidget);
    expect(find.text('2 / 8'), findsOneWidget);
    await tester.tap(find.byTooltip('إيقاف الحركة'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 6));
    expect(find.text('2 / 8'), findsOneWidget);
    await tester.tap(find.byTooltip('التالي'));
    await tester.pumpAndSettle();
    expect(find.text('3 / 8'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    expect(tester.takeException(), isNull);
  });

  testWidgets('services banner opens bilingual portfolio page', (tester) async {
    final controller = AppController();
    await tester.pumpWidget(AppState(
      controller: controller,
      child: const MaterialApp(home: Scaffold(body: DevelopmentServicesBanner())),
    ));
    await tester.tap(find.text('خدمات البرمجة وأعمالنا'));
    await tester.pumpAndSettle();
    expect(find.byType(DevelopmentServicesScreen), findsOneWidget);
    expect(find.text('م. نور جاد — المطوّر ومنسّق المشروع'), findsOneWidget);
    expect(find.text('م. عبدالرحمن — منسق المشاريع'), findsOneWidget);
    expect(find.text('+20 104 005 6434'), findsOneWidget);
    expect(find.text('+20 109 996 7350'), findsOneWidget);
    // The project screens slide on a timer: close the page so no timer is left running.
    await tester.pumpWidget(const SizedBox.shrink());
    expect(tester.takeException(), isNull);
  });
}
