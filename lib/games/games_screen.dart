import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/strings.dart';
import '../repo.dart';
import '../screens/shell.dart';
import '../web_page_frame.dart';
import 'chess_game.dart';
import 'gift_doors.dart';
import 'game_2048.dart';
import 'memory_game.dart';
import 'snake_game.dart';
import 'tic_tac_toe.dart';

/// Best scores, kept on the phone.
class GameScores {
  /// Best score on this phone or on the account (whichever is better), so it follows the user's email.
  static Future<int> best(String game, {bool lowerIsBetter = false}) async {
    int? local;
    try {
      local = (await SharedPreferences.getInstance()).getInt('best_$game');
    } catch (_) {}
    final online = await Repo.myScore(game);
    if (local == null) return online ?? 0;
    if (online == null) return local;
    return lowerIsBetter ? (local < online ? local : online) : (local > online ? local : online);
  }

  /// Saves [score] if it beats the old best (or is lower, when [lowerIsBetter]). Returns the best.
  /// Also sends it to the online leaderboard (when logged in).
  static Future<int> submit(String game, int score, {bool lowerIsBetter = false}) async {
    Repo.submitScore(game, score, lowerIsBetter: lowerIsBetter);
    try {
      final prefs = await SharedPreferences.getInstance();
      final old = prefs.getInt('best_$game');
      final better = old == null || (lowerIsBetter ? score < old : score > old);
      if (better) await prefs.setInt('best_$game', score);
      return better ? score : old;
    } catch (_) {
      return score;
    }
  }
}

/// Small classic games to pass the time.
class GamesScreen extends StatelessWidget {
  const GamesScreen({super.key, this.saveGame, this.saveScore});

  /// A browser game's result passed by the website (see [saveArcadeScore]).
  final String? saveGame, saveScore;

  static final classics = <(String, String, IconData, List<Color>, Widget)>[
      ('game_snake', 'game_snake_sub', Icons.gesture, const [Color(0xFF2B8A3E), Color(0xFF69DB7C)], const SnakeGame()),
      ('game_2048', 'game_2048_sub', Icons.grid_4x4, const [Color(0xFFE8590C), Color(0xFFFFA94D)], const Game2048()),
      ('game_xo', 'game_xo_sub', Icons.close, const [Color(0xFF1C4FB8), Color(0xFF74C0FC)], const TicTacToe()),
      ('game_memory', 'game_memory_sub', Icons.style, const [Color(0xFF862E9C), Color(0xFFDA77F2)], const MemoryGame()),
      ('game_chess', 'game_chess_sub', Icons.castle_outlined, const [Color(0xFF2B2A33), Color(0xFF8D6E63)], const ChessGame()),
    ];
  static final browser = <(String, String, String, IconData, Color)>[
      ('race', 'arcade_race', 'arcade_race_desc', Icons.directions_car_filled, const Color(0xFFB94E20)),
      ('build', 'arcade_build', 'arcade_build_desc', Icons.grid_view_rounded, const Color(0xFF287B55)),
      ('dash', 'arcade_dash', 'arcade_dash_desc', Icons.terrain, const Color(0xFF98652B)),
      ('soccer', 'arcade_soccer', 'arcade_soccer_desc', Icons.sports_soccer, const Color(0xFF236C58)),
      ('speedball', 'arcade_speedball', 'arcade_speedball_desc', Icons.sports_tennis, const Color(0xFF1C718A)),
      ('bowling', 'arcade_bowling', 'arcade_bowling_desc', Icons.sports_baseball, const Color(0xFF6750A4)),
    ];
  static Future<void> browserGame(BuildContext context,String id) async {
      var opened = false;
      try {
        final uri = kIsWeb ? Uri.base.resolve('/arcade/?game=$id') : Uri.https('qetaatak.com', '/arcade/', {'game': id});
        opened = await launchUrl(uri, mode: LaunchMode.externalApplication, webOnlyWindowName: '_self');
      } catch (_) {}
      if (!opened && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.tr('externalLinkFailed'))));
      }
    }
  /// Opens a classic game by its short name (snake, 2048, xo, memory, chess), as linked from the website's games page.
  static void openClassic(BuildContext context, String? key) {
    for (final g in classics) {
      if (g.$1 == 'game_$key') {
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => g.$5));
        return;
      }
    }
  }

  /// After a browser game the website links here with the result. Asks for sign-in if needed,
  /// saves the score on the account, then opens the gift doors (they say so when today's gift is already taken).
  static Future<void> saveArcadeScore(BuildContext context, String? game, String? score) async {
    final n = int.tryParse(score ?? '');
    if (!browser.any((g) => g.$1 == game) || n == null || n < 0 || n > 10000000) return;
    if (!await requireAuth(context) || !context.mounted) return;
    await Repo.submitScore('arcade_$game', n);
    final added = await Repo.claimGamePoints(game!);
    if (!context.mounted) return;
    final note = added == null || added == 0 ? context.tr(added == 0 ? 'arcadePointsLimit' : 'arcadeScoreSaved')
        : context.tr('arcadePointsAdded').replaceAll('{n}', '$added');
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(note)));
    await openDailyGift(context);
  }

  static Widget homeLinks(BuildContext context)=>Wrap(spacing:8,runSpacing:6,children:[
    ActionChip(avatar:const Icon(Icons.redeem),label:Text(context.tr('doorGame')),
      onPressed:()=>openDailyGift(context)),
    for(final g in classics) ActionChip(avatar:Icon(g.$3,color:g.$4.first),label:Text(context.tr(g.$1)),
      onPressed:()=>Navigator.of(context).push(MaterialPageRoute(builder:(_)=>g.$5))),
    for(final g in browser) ActionChip(avatar:Icon(g.$4,color:g.$5),label:Text(context.tr(g.$2)),
      onPressed:()=>browserGame(context,g.$1)),
  ]);

  @override
  Widget build(BuildContext context) {
    Widget tile(String title, String sub, IconData icon, Color color, VoidCallback tap) {
      final scheme = Theme.of(context).colorScheme;
      return Material(
        color: scheme.surfaceContainer,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: BorderSide(color: scheme.outlineVariant)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(onTap: tap, child: Padding(
          padding: const EdgeInsets.all(13),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(width: 44, height: 44, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(12)),
              child: Icon(icon, color: Colors.white, size: 25)),
            const SizedBox(height: 12),
            Text(context.tr(title), maxLines: 2, overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
            const SizedBox(height: 4),
            Expanded(child: Text(context.tr(sub), maxLines: 3, overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant))),
            const SizedBox(height: 8),
            Row(children: [
              Icon(Icons.play_circle_fill, size: 18, color: scheme.primary),
              const SizedBox(width: 5),
              Text(context.tr('play'), style: TextStyle(color: scheme.primary, fontWeight: FontWeight.w800)),
            ]),
          ]),
        )),
      );
    }
    Widget grid(List<Widget> items) => SliverPadding(padding: const EdgeInsets.symmetric(horizontal: 16),
      sliver: SliverGrid(
        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 270, mainAxisSpacing: 12,
          crossAxisSpacing: 12, mainAxisExtent: 190),
        delegate: SliverChildListDelegate(items),
      ));
    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('games')),
        actions: [TextButton.icon(
          onPressed: () async {
            if (!await requireAuth(context) || !context.mounted) return;
            Navigator.of(context).push(MaterialPageRoute(builder: (_) => const LeaderboardScreen()));
          },
          icon: const Icon(Icons.emoji_events_outlined),
          label: Text(context.tr('leaderboard')),
        )],
      ),
      body: CustomScrollView(slivers: [
        SliverToBoxAdapter(child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
          child: Text(context.tr('gamesPlayIntro'), style: Theme.of(context).textTheme.bodyMedium),
        )),
        SliverToBoxAdapter(child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: FilledButton.icon(
            onPressed: () => openDailyGift(context),
            icon: const Icon(Icons.redeem_rounded),
            label: Text(context.tr('doorGame')),
          ),
        )),
        if (saveGame != null) SliverToBoxAdapter(child: _SaveArcadeScore(game: saveGame!, score: saveScore)),
        if(Shell.current!=null && myId!=null)SliverToBoxAdapter(child:_GamePreferences(key:ValueKey(myId),uid:myId!)),
        grid([
          for (final g in classics) tile(g.$1, g.$2, g.$3, g.$4.first, () {
            Navigator.of(context).push(MaterialPageRoute(builder: (_) => g.$5));
          }),
          for (final g in browser) tile(g.$2, g.$3, g.$4, g.$5, () => browserGame(context,g.$1)),
        ]),
        const SliverToBoxAdapter(child: SizedBox(height: 24)),
      ]),
    ).webFrame(maxWidth: 1100);
  }
}

/// Score chip used on the game screens.
class ScoreBox extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  const ScoreBox(this.label, this.value, {super.key, this.color = const Color(0xFF495057)});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(10)),
        child: Column(children: [
          Text(label, style: const TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.w700)),
          Text(value, style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w900)),
        ]),
      );
}

/// Top players for each game (online, logged-in players only).
class LeaderboardScreen extends StatelessWidget {
  const LeaderboardScreen({super.key});

  // (game key, title key, lower is better)
  static const boards = [
    ('snake', 'game_snake', false),
    ('2048', 'game_2048', false),
    ('memory_8', 'game_memory', true),
    ('chess_wins', 'game_chess', false),
    ('xo_hard_wins', 'game_xo', false),
    ('arcade_race', 'arcade_race', false),
    ('arcade_build', 'arcade_build', false),
    ('arcade_dash', 'arcade_dash', false),
    ('arcade_soccer', 'arcade_soccer', false),
    ('arcade_speedball', 'arcade_speedball', false),
    ('arcade_bowling', 'arcade_bowling', false),
  ];

  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: boards.length,
        child: Scaffold(
          appBar: AppBar(
            title: Text('🏆 ${context.tr('leaderboard')}'),
            bottom: TabBar(isScrollable: true, tabAlignment: TabAlignment.start, tabs: [
              for (final b in boards) Tab(text: context.tr(b.$2)),
            ]),
          ),
          body: TabBarView(children: [
            for (final b in boards)
              FutureBuilder<List<Map<String, dynamic>>>(
                future: Repo.leaderboard(b.$1, lowerIsBetter: b.$3),
                builder: (context, s) {
                  if (s.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
                  final rows = s.data ?? const [];
                  if (rows.isEmpty) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(context.tr(myId == null ? 'leaderboardLogin' : 'leaderboardEmpty'),
                            textAlign: TextAlign.center),
                      ),
                    );
                  }
                  return ListView.separated(
                    padding: const EdgeInsets.all(12),
                    itemCount: rows.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 6),
                    itemBuilder: (_, i) {
                      final r = rows[i];
                      final rank = (r['rank'] as num).toInt();
                      final me = r['me'] == true;
                      return Container(
                        decoration: BoxDecoration(
                          color: me ? const Color(0xFFFFF3BF) : Colors.white,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: ListTile(
                          leading: CircleAvatar(
                            backgroundColor: rank == 1
                                ? const Color(0xFFFCC419)
                                : rank == 2
                                    ? const Color(0xFFCED4DA)
                                    : rank == 3
                                        ? const Color(0xFFE8590C)
                                        : const Color(0xFFF1F3F5),
                            child: Text(rank <= 3 ? ['🥇', '🥈', '🥉'][rank - 1] : '$rank'),
                          ),
                          title: Text('${r['name']}${me ? '  (${context.tr('you')})' : ''}',
                              style: TextStyle(fontWeight: me ? FontWeight.w900 : FontWeight.w600)),
                          trailing: Text('${r['score']}',
                              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
                        ),
                      );
                    },
                  );
                },
              ),
          ]),
        ),
      );
}


class _GamePreferences extends StatefulWidget{
  final String uid;
  const _GamePreferences({super.key,required this.uid});
  @override
  State<_GamePreferences> createState()=>_GamePreferencesState();
}
class _GamePreferencesState extends State<_GamePreferences>{
  bool? enabled;
  bool busy=false;
  @override
  void initState(){super.initState();load();}
  Future<void> load()async{
    try{
      final row=await db.from('game_reminders').select('user_id').eq('user_id',widget.uid).maybeSingle();
      if(mounted)setState(()=>enabled=row!=null);
    }catch(_){if(mounted)setState(()=>enabled=false);}
  }
  Future<void> change(bool value)async{
    setState(()=>busy=true);
    try{
      if(value){
        await db.from('game_reminders').insert({'user_id':widget.uid});
      }else{
        await db.from('game_reminders').delete().eq('user_id',widget.uid);
      }
      enabled=value;
    }catch(_){
      if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(context.tr('error'))));
      await load();
    }finally{if(mounted)setState(()=>busy=false);}
  }
  @override
  Widget build(BuildContext context)=>Column(children:[
    ValueListenableBuilder<GiftData?>(valueListenable:dailyScore,builder:(_,state,child)=>
      state!=null&&state['owner']==widget.uid?StreakLine(state):const SizedBox.shrink()),
    SwitchListTile(value:enabled??false,onChanged:busy||enabled==null?null:change,
      title:Text(context.tr('gameReminder')),subtitle:Text(context.tr('gameReminderHint'))),
  ]);
}

/// Runs [GamesScreen.saveArcadeScore] once, from the Games page itself, so the gift doors open on top of it.
class _SaveArcadeScore extends StatefulWidget {
  final String game;
  final String? score;
  const _SaveArcadeScore({required this.game, this.score});
  @override
  State<_SaveArcadeScore> createState() => _SaveArcadeScoreState();
}

class _SaveArcadeScoreState extends State<_SaveArcadeScore> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) GamesScreen.saveArcadeScore(context, widget.game, widget.score);
    });
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
