import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qetaatak/app_state.dart';
import 'package:qetaatak/screens/development_services_screen.dart';

void main() {
  testWidgets('services banner opens bilingual portfolio page', (tester) async {
    final controller = AppController();
    await tester.pumpWidget(AppState(
      controller: controller,
      child: const MaterialApp(home: Scaffold(body: DevelopmentServicesBanner())),
    ));
    await tester.tap(find.byType(DevelopmentServicesBanner));
    await tester.pumpAndSettle();
    expect(find.byType(DevelopmentServicesScreen), findsOneWidget);
    expect(find.text('م. نور جاد — المطور'), findsOneWidget);
    expect(find.text('م. عبدالرحمن — منسق المشاريع'), findsOneWidget);
    expect(find.text('+20 104 005 6434'), findsOneWidget);
    expect(find.text('+20 109 996 7350'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
