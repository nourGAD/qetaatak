import 'package:flutter/material.dart';

import 'l10n/strings.dart';
import 'repo.dart';
import 'screens/community_screen.dart' show VideoBox;
import 'theme.dart';

/// "First time posting? See how" — a short illustrated walk-through on the add-ad screen. If the admin set a
/// how-to video (app_config 'post_help' → {"video": "<link>"}) it plays at the top.
class PostHelpCard extends StatelessWidget {
  const PostHelpCard({super.key});

  @override
  Widget build(BuildContext context) => Card(
        elevation: 0,
        margin: const EdgeInsets.only(bottom: 12),
        color: const Color(0xFFFFF4E6),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => PostHelp.show(context),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(children: [
              const CircleAvatar(radius: 20, backgroundColor: Color(0xFFE8590C), child: Icon(Icons.play_arrow_rounded, color: Colors.white)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(context.tr('helpTitle'), style: const TextStyle(fontWeight: FontWeight.w800)),
                  Text(context.tr('helpSub'), style: const TextStyle(fontSize: 12)),
                ]),
              ),
              const Icon(Icons.chevron_right),
            ]),
          ),
        ),
      );
}

class PostHelp {
  PostHelp._();
  static String? _video;
  static bool _loaded = false;

  static Future<String?> video() async {
    if (_loaded) return _video;
    try {
      final row = await db.from('app_config').select('value').eq('key', 'post_help').maybeSingle();
      final v = (row?['value'] as Map?)?['video'];
      _video = v is String && v.startsWith('http') ? v : null;
    } catch (_) {}
    _loaded = true;
    return _video;
  }

  static Future<void> show(BuildContext context) => showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (_) => const FractionallySizedBox(heightFactor: 0.88, child: _HelpSheet()),
      );
}

class _HelpSheet extends StatefulWidget {
  const _HelpSheet();
  @override
  State<_HelpSheet> createState() => _HelpSheetState();
}

class _HelpSheetState extends State<_HelpSheet> {
  final _page = PageController();
  int _i = 0;
  late final Future<String?> _video = PostHelp.video();

  static const _steps = <(IconData, Color, String, String)>[
    (Icons.add_a_photo_outlined, Color(0xFF1971C2), 'help1', 'help1b'),
    (Icons.category_outlined, Color(0xFF7048E8), 'help2', 'help2b'),
    (Icons.payments_outlined, Color(0xFF2B8A3E), 'help3', 'help3b'),
    (Icons.place_outlined, Color(0xFFE8590C), 'help4', 'help4b'),
    (Icons.rocket_launch_outlined, Color(0xFFD6336C), 'help5', 'help5b'),
    (Icons.move_down, Color(0xFF0B7285), 'help6', 'help6b'),
  ];

  @override
  void dispose() {
    _page.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(children: [
          Text(context.tr('helpTitle'), style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 10),
          FutureBuilder<String?>(
            future: _video,
            builder: (_, s) => s.data == null
                ? const SizedBox.shrink()
                : Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: ClipRRect(borderRadius: BorderRadius.circular(14), child: VideoBox(url: s.data!)),
                  ),
          ),
          Expanded(
            child: PageView.builder(
              controller: _page,
              itemCount: _steps.length,
              onPageChanged: (i) => setState(() => _i = i),
              itemBuilder: (_, i) {
                final (icon, color, t, b) = _steps[i];
                return Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Container(
                    width: 150,
                    height: 150,
                    decoration: BoxDecoration(color: color.withValues(alpha: 0.12), shape: BoxShape.circle),
                    child: Stack(alignment: Alignment.center, children: [
                      Icon(icon, size: 72, color: color),
                      PositionedDirectional(
                        top: 10,
                        end: 10,
                        child: CircleAvatar(radius: 16, backgroundColor: color,
                            child: Text('${i + 1}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800))),
                      ),
                    ]),
                  ),
                  const SizedBox(height: 22),
                  Text(context.tr(t), textAlign: TextAlign.center, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 10),
                  Text(context.tr(b), textAlign: TextAlign.center, style: const TextStyle(fontSize: 14.5, height: 1.6)),
                ]);
              },
            ),
          ),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (var i = 0; i < _steps.length; i++)
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                margin: const EdgeInsets.all(3),
                width: i == _i ? 18 : 7,
                height: 7,
                decoration: BoxDecoration(color: i == _i ? AppColors.primary : Colors.grey.shade400, borderRadius: BorderRadius.circular(4)),
              ),
          ]),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(0, 46)),
              onPressed: () => _i == _steps.length - 1
                  ? Navigator.pop(context)
                  : _page.nextPage(duration: const Duration(milliseconds: 250), curve: Curves.easeOut),
              child: Text(context.tr(_i == _steps.length - 1 ? 'helpStart' : 'next')),
            ),
          ),
        ]),
      );
}
