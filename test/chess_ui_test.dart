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
      await tester.tap(f);
      await tester.pump(const Duration(milliseconds: 50));
    }

    String board() => List.generate(64, (s) {
          final t = tester.widget<GestureDetector>(find.byKey(ValueKey('sq$s')));
          return t.child.toString().length.toString();
        }).join(',');

    // White moves e2-e4 (squares 52 → 36)
    final before = board();
    await tapSq(52);
    await tapSq(36);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    final afterFirst = board();
    expect(afterFirst != before, true);

    // Second white move: g1-f3 (62 → 45)
    await tapSq(62);
    await tapSq(45);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();

    // Third: f1-c4 (61 → 34) — needs e-pawn moved, works unless a black piece blocks
    final state = tester.state(find.byType(ChessGame)) as dynamic;
    // ignore: avoid_print
    print('after 2 moves, white to move: ${state.toString()}');
    expect(find.textContaining('دور الأبيض'), findsOneWidget);
    expect(find.descendant(of: find.byKey(const ValueKey('sq45')), matching: find.text('♞')), findsOneWidget,
        reason: 'knight should be on f3 after the second move');
    expect(find.descendant(of: find.byKey(const ValueKey('sq36')), matching: find.text('♟')), findsOneWidget,
        reason: 'pawn should be on e4');
  });
}
