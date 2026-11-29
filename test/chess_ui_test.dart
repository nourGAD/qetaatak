import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qetaatak/app_state.dart';
import 'package:qetaatak/games/chess_game.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('can keep playing after the first move', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(500, 1100));
    await tester.pumpWidget(AppState(
      controller: AppController(),
      child: const MaterialApp(home: ChessGame()),
    ));
    await tester.pumpAndSettle();

    Future<void> tapSq(int s) async {
      final f = find.byKey(ValueKey('sq$s'));
      await tester.ensureVisible(f);
      await tester.pumpAndSettle();
      await tester.tap(f, warnIfMissed: true);
      await tester.pump(const Duration(milliseconds: 50));
    }

    bool has(int s, String piece) =>
        find.descendant(of: find.byKey(ValueKey('sq$s')), matching: find.byKey(ValueKey('piece-$piece'))).evaluate().isNotEmpty;

    void status(String step) {
      final texts = find.byType(Text).evaluate().map((e) => (e.widget as Text).data).whereType<String>().toList();
      // ignore: avoid_print
      print('$step → ${texts.where((t) => t.contains('دور') || t.contains('بيفكر') || t.contains('كش')).toList()}');
    }

    status('start');
    await tapSq(52);
    await tapSq(36);
    status('after e4 tap');
    expect(has(36, 'P'), true, reason: 'pawn on e4');
    // The computer thinks on a real background thread: let real time pass.
    await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 3)));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 1)));
    await tester.pumpAndSettle();
    status('after computer');

    await tapSq(62);
    await tapSq(45);
    status('after Nf3 tap');
    expect(has(45, 'N'), true, reason: 'knight on f3');
    // The computer thinks on a real background thread: let real time pass.
    await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 3)));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 1)));
    await tester.pumpAndSettle();
    status('after computer 2');

    await tapSq(61);
    await tapSq(52);
    expect(has(52, 'B'), true, reason: 'bishop on e2');
    status('end');
    await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 3)));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 1)));
    await tester.pumpAndSettle();
    status('after computer 3');
  });
}
