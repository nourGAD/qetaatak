import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';

import '../l10n/strings.dart';
import '../repo.dart';
import '../share.dart';
import '../share_card.dart';
import '../social.dart';
import '../theme.dart';
import '../widgets.dart';
import 'category_screen.dart';
import 'seller_screen.dart';
import 'shell.dart';

Future<bool> _confirm(BuildContext context, String text) async =>
    await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: Text(text),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(ctx.tr('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(ctx.tr('delete'))),
        ],
      ),
    ) ==
    true;

String sectionName(BuildContext context, String key) {
  final s = socialSections.where((x) => x.key == key).firstOrNull;
  if (s == null) return key;
  return '${s.emoji} ${context.isAr ? s.ar : s.en}';
}

/// Section chip: the section's picture (if any) + name.
Widget sectionChip(BuildContext context, SocialSection s, bool selected, VoidCallback onTap) => ChoiceChip(
      avatar: s.image == null ? null : CircleAvatar(backgroundImage: NetworkImage(s.image!)),
      label: Text(s.image == null ? sectionName(context, s.key) : (context.isAr ? s.ar : s.en)),
      selected: selected,
      onSelected: (_) => onTap(),
    );

/// The post text in the reader's language (team posts have English too).
String postText(BuildContext context, Post p) => !context.isAr && (p.bodyEn ?? '').isNotEmpty ? p.bodyEn! : p.body;

/// "مجتمع قطعتك": posts by section, likes and comments.
class CommunityScreen extends StatefulWidget {
  final String? initialSection;
  const CommunityScreen({super.key, this.initialSection});
  @override
  State<CommunityScreen> createState() => _CommunityScreenState();
}

class _CommunityScreenState extends State<CommunityScreen> {
  late String? _section = widget.initialSection;
  static const _following = '_following';
  final _posts = <Post>[];
  bool _loading = true, _more = true, _loadingMore = false;
  Object? _error;
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _load();
    Social.refreshAdmin().then((_) {
      if (mounted) setState(() {});
    });
    Social.loadSections().then((_) {
      if (mounted) setState(() {});
    });
    _scroll.addListener(() {
      if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 600) _loadMore();
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await Social.feed(section: _section == _following ? null : _section, following: _section == _following);
      if (!mounted) return;
      setState(() {
        _posts
          ..clear()
          ..addAll(list);
        _more = list.length >= 15;
        _loading = false;
      });
    } catch (e) {
      if (mounted) setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  Future<void> _loadMore() async {
    if (!_more || _loadingMore || _loading || _posts.isEmpty) return;
    _loadingMore = true;
    try {
      final list = await Social.feed(
          section: _section == _following ? null : _section, following: _section == _following, before: _posts.last.createdAt);
      if (mounted) setState(() {
        _posts.addAll(list);
        _more = list.length >= 15;
      });
    } catch (_) {}
    _loadingMore = false;
  }

  Future<void> _compose() async {
    if (!await requireAuth(context) || !mounted) return;
    final done = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => ComposePostScreen(section: _section == null || _section == _following ? 'general' : _section!)),
    );
    if (done == true) _load();
  }

  Future<bool> _hideSection() async {
    final key = _section;
    if (key == null || !await _confirm(context, context.tr('adminHideSectionAsk'))) return false;
    try {
      await Social.hideSection(key);
      _section = null;
      return true;
    } catch (e) {
      if (mounted) showSnack(context, context.tr(Repo.errorKey(e)));
      return false;
    }
  }

  void _setSection(String? s) {
    if (s == _section) return;
    setState(() => _section = s);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final catName = _section == null ? null : socialSectionCategory[_section];
    final cat = catName == null ? null : Repo.topCategories.where((c) => c.nameEn == catName).firstOrNull;
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('community')), actions: [
        if (Social.isAdmin)
          PopupMenuButton<String>(
            icon: const Icon(Icons.admin_panel_settings_outlined),
            onSelected: (v) async {
              final changed = switch (v) {
                'section' => await adminSectionDialog(context),
                'feature' => await adminFeatureDialog(context),
                _ => await _hideSection(),
              };
              if (changed) {
                await Social.loadSections();
                _load();
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem(value: 'section', child: Text('➕ ${context.tr('adminNewSection')}')),
              PopupMenuItem(value: 'feature', child: Text('✨ ${context.tr('adminNewFeature')}')),
              if (_section != null && _section != _following && _section != 'general' && _section != 'qetaatak')
                PopupMenuItem(value: 'hide', child: Text('🙈 ${context.tr('adminHideSection')}')),
            ],
          ),
      ]),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _compose,
        icon: const Icon(Icons.edit_outlined),
        label: Text(context.tr('newPost')),
      ),
      body: Column(children: [
        SizedBox(
          height: 52,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            children: [
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 6),
                child: ChoiceChip(label: Text('🌐 ${context.tr('all')}'), selected: _section == null, onSelected: (_) => _setSection(null)),
              ),
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 6),
                child: ChoiceChip(
                  label: Text('👥 ${context.tr('followingTab')}'),
                  selected: _section == _following,
                  onSelected: (_) async {
                    if (!await requireAuth(context)) return;
                    _setSection(_following);
                  },
                ),
              ),
              for (final s in socialSections)
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 6),
                  child: sectionChip(context, s, _section == s.key, () => _setSection(s.key)),
                ),
            ],
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _load,
            child: _loading
                ? const LoadingSkeleton()
                : _error != null
                    ? ListView(children: [
                        const SizedBox(height: 80),
                        Center(child: Text(context.tr(Repo.errorKey(_error!)))),
                        Center(child: TextButton(onPressed: _load, child: Text(context.tr('retry')))),
                      ])
                    : ListView.builder(
                        controller: _scroll,
                        padding: const EdgeInsets.fromLTRB(10, 0, 10, 90),
                        itemCount: _posts.length + 2,
                        itemBuilder: (context, i) {
                          if (i == 0) {
                            if (cat == null) return const SizedBox.shrink();
                            return Card(
                              color: const Color(0xFFFFF4E6),
                              child: ListTile(
                                leading: const Icon(Icons.storefront_outlined, color: AppColors.primary),
                                title: Text(context.tr('communityAdsIn', args: {'s': context.pick(cat.nameAr, cat.nameEn)}),
                                    style: const TextStyle(fontWeight: FontWeight.w700)),
                                trailing: const Icon(Icons.chevron_left),
                                onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => CategoryScreen(category: cat))),
                              ),
                            );
                          }
                          if (i == _posts.length + 1) {
                            if (_posts.isEmpty) {
                              return Padding(
                                padding: const EdgeInsets.all(40),
                                child: Column(children: [
                                  const Text('📝', style: TextStyle(fontSize: 44)),
                                  const SizedBox(height: 8),
                                  Text(context.tr(_section == _following ? 'followingPostsEmpty' : 'communityEmpty'), textAlign: TextAlign.center),
                                ]),
                              );
                            }
                            return _more
                                ? const Padding(padding: EdgeInsets.all(20), child: Center(child: CircularProgressIndicator()))
                                : const SizedBox(height: 20);
                          }
                          final p = _posts[i - 1];
                          return PostCard(
                            post: p,
                            onRemoved: () => setState(() => _posts.remove(p)),
                            onChanged: () => setState(() {}),
                          );
                        },
                      ),
          ),
        ),
      ]),
    );
  }
}

/// One post in the feed.
class PostCard extends StatefulWidget {
  final Post post;
  final VoidCallback? onRemoved, onChanged;
  final bool full;
  const PostCard({super.key, required this.post, this.onRemoved, this.onChanged, this.full = false});
  @override
  State<PostCard> createState() => _PostCardState();
}

class _PostCardState extends State<PostCard> {
  Post get p => widget.post;
  bool _expanded = false;

  Future<void> _like() async {
    if (!await requireAuth(context) || !mounted) return;
    final was = p.liked;
    setState(() {
      p.liked = !was;
      p.likeCount += was ? -1 : 1;
    });
    try {
      await Social.setLike(p.id, !was);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        p.liked = was;
        p.likeCount += was ? 1 : -1;
      });
      showSnack(context, context.tr(Repo.errorKey(e)));
    }
    widget.onChanged?.call();
  }

  Future<void> _openComments() async {
    if (widget.full) return;
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => PostScreen(postId: p.id, initial: p)));
    if (mounted) setState(() {});
  }

  Future<void> _menu(String v) async {
    switch (v) {
      case 'share':
        final yt = Social.youtubeId(p.linkUrl);
        await showShareCard(
          context,
          ShareCardData(
            title: postText(context, p).isEmpty
                ? sectionName(context, p.section)
                : (postText(context, p).length > 90 ? '${postText(context, p).substring(0, 90)}…' : postText(context, p)),
            subtitle: '${p.asBrand ? context.tr('appName') : p.authorName ?? ''} · ${sectionName(context, p.section)}',
            link: postLink(p.id),
            imageUrl: p.images.isNotEmpty ? p.images.first : yt == null ? null : 'https://img.youtube.com/vi/$yt/hqdefault.jpg',
            badge: '🗣️ ${context.tr('community')}',
          ),
        );
      case 'report':
        if (!await requireAuth(context) || !mounted) return;
        final reason = await showDialog<String>(
          context: context,
          builder: (ctx) {
            final c = TextEditingController();
            return AlertDialog(
              title: Text(ctx.tr('reportPost')),
              content: TextField(controller: c, maxLength: 300, decoration: InputDecoration(hintText: ctx.tr('reportReasonHint'))),
              actions: [
                TextButton(onPressed: () => Navigator.pop(ctx), child: Text(ctx.tr('cancel'))),
                FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: Text(ctx.tr('send'))),
              ],
            );
          },
        );
        if (reason == null) return;
        try {
          await Social.report(p.id, reason);
          if (mounted) showSnack(context, context.tr('reportThanks'));
        } catch (e) {
          if (mounted) showSnack(context, context.tr(Repo.errorKey(e)));
        }
      case 'delete':
        final ok = await _confirm(context, context.tr('deletePostAsk'));
        if (!ok) return;
        try {
          await Social.removePost(p.id);
          widget.onRemoved?.call();
          if (mounted && widget.full) Navigator.of(context).pop();
        } catch (e) {
          if (mounted) showSnack(context, context.tr(Repo.errorKey(e)));
        }
    }
  }

  @override
  Widget build(BuildContext context) {
    final mine = p.userId == myId;
    final cs = Theme.of(context).colorScheme;
    final body = postText(context, p);
    final long = body.length > 280 && !_expanded && !widget.full;
    final link = p.linkUrl;
    final yt = Social.youtubeId(link);
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        ListTile(
          contentPadding: const EdgeInsetsDirectional.only(start: 12, end: 0),
          leading: GestureDetector(
            onTap: p.asBrand
                ? null
                : () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => SellerScreen(sellerId: p.userId))),
            child: AuthorAvatar(url: p.authorAvatar, brand: p.asBrand),
          ),
          title: Row(children: [
            Flexible(
              child: Text(p.asBrand ? context.tr('appName') : p.authorName ?? context.tr('user'),
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800)),
            ),
            if (p.authorVerified || p.asBrand) ...[
              const SizedBox(width: 4),
              const Icon(Icons.verified, size: 15, color: Color(0xFF1971C2)),
            ],
          ]),
          subtitle: Text('${sectionName(context, p.section)} · ${context.timeAgo(p.createdAt)}',
              style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
          trailing: PopupMenuButton<String>(
            onSelected: _menu,
            itemBuilder: (_) => [
              PopupMenuItem(value: 'share', child: Text(context.tr('share'))),
              if (!mine) PopupMenuItem(value: 'report', child: Text(context.tr('reportPost'))),
              if (mine || Social.isAdmin) PopupMenuItem(value: 'delete', child: Text(context.tr('delete'))),
            ],
          ),
        ),
        if (body.isNotEmpty)
          InkWell(
            onTap: long ? () => setState(() => _expanded = true) : _openComments,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
              child: Text.rich(
                TextSpan(children: [
                  TextSpan(text: long ? '${body.substring(0, 260)}… ' : body),
                  if (long) TextSpan(text: context.tr('readMore'), style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.w700)),
                ]),
                style: const TextStyle(fontSize: 15, height: 1.5),
              ),
            ),
          ),
        if (p.images.isNotEmpty) _Photos(urls: p.images),
        if (p.videoUrl != null) VideoBox(url: p.videoUrl!),
        if (link != null)
          InkWell(
            onTap: () => launchUrl(Uri.parse(link), mode: LaunchMode.externalApplication),
            child: Container(
              margin: const EdgeInsets.fromLTRB(12, 4, 12, 8),
              decoration: BoxDecoration(border: Border.all(color: cs.outlineVariant), borderRadius: BorderRadius.circular(12)),
              clipBehavior: Clip.antiAlias,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                if (yt != null)
                  AspectRatio(
                    aspectRatio: 16 / 9,
                    child: Stack(fit: StackFit.expand, children: [
                      NetImage('https://img.youtube.com/vi/$yt/hqdefault.jpg'),
                      const Center(child: Icon(Icons.play_circle_fill, size: 64, color: Colors.white)),
                    ]),
                  ),
                ListTile(
                  dense: true,
                  leading: Icon(_linkIcon(link), color: AppColors.primary),
                  title: Text(Uri.parse(link).host.replaceFirst('www.', ''), style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text(context.tr('openLink')),
                ),
              ]),
            ),
          ),
        const Divider(height: 1),
        Row(children: [
          Expanded(
            child: TextButton.icon(
              onPressed: _like,
              icon: Icon(p.liked ? Icons.favorite : Icons.favorite_border, color: p.liked ? Colors.red : cs.onSurfaceVariant),
              label: Text('${p.likeCount > 0 ? '${p.likeCount} ' : ''}${context.tr('like')}',
                  style: TextStyle(color: p.liked ? Colors.red : cs.onSurfaceVariant)),
            ),
          ),
          Expanded(
            child: TextButton.icon(
              onPressed: () => _menu('share'),
              icon: Icon(Icons.share_outlined, color: cs.onSurfaceVariant),
              label: Text(context.tr('share'), style: TextStyle(color: cs.onSurfaceVariant)),
            ),
          ),
          Expanded(
            child: TextButton.icon(
              onPressed: _openComments,
              icon: Icon(Icons.chat_bubble_outline, color: cs.onSurfaceVariant),
              label: Text('${p.commentCount > 0 ? '${p.commentCount} ' : ''}${context.tr('comment')}',
                  style: TextStyle(color: cs.onSurfaceVariant)),
            ),
          ),
        ]),
      ]),
    );
  }

  static IconData _linkIcon(String url) {
    if (url.contains('youtu')) return Icons.smart_display_outlined;
    if (url.contains('tiktok')) return Icons.music_note_outlined;
    if (url.contains('facebook') || url.contains('fb.watch')) return Icons.facebook;
    if (url.contains('instagram')) return Icons.camera_alt_outlined;
    return Icons.link;
  }
}

class _Photos extends StatelessWidget {
  final List<String> urls;
  const _Photos({required this.urls});

  void _open(BuildContext context, int i) => Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => Scaffold(
          backgroundColor: Colors.black,
          appBar: AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white),
          body: PageView(
            controller: PageController(initialPage: i),
            children: [for (final u in urls) InteractiveViewer(child: Center(child: NetImage(u, fit: BoxFit.contain)))],
          ),
        ),
      ));

  @override
  Widget build(BuildContext context) {
    Widget tile(int i) => GestureDetector(onTap: () => _open(context, i), child: NetImage(urls[i]));
    if (urls.length == 1) return AspectRatio(aspectRatio: 4 / 3, child: tile(0));
    return AspectRatio(
      aspectRatio: 4 / 3,
      child: GridView.count(
        crossAxisCount: 2,
        mainAxisSpacing: 2,
        crossAxisSpacing: 2,
        physics: const NeverScrollableScrollPhysics(),
        childAspectRatio: urls.length == 2 ? 2 / 3 : 4 / 3,
        children: [for (var i = 0; i < urls.length; i++) tile(i)],
      ),
    );
  }
}

/// A short clip: tap to play / pause.
class VideoBox extends StatefulWidget {
  final String url;
  const VideoBox({super.key, required this.url});
  @override
  State<VideoBox> createState() => _VideoBoxState();
}

class _VideoBoxState extends State<VideoBox> {
  VideoPlayerController? _c;
  bool _failed = false;

  Future<void> _start() async {
    if (_c != null) {
      _c!.value.isPlaying ? await _c!.pause() : await _c!.play();
      setState(() {});
      return;
    }
    final c = VideoPlayerController.networkUrl(Uri.parse(widget.url));
    setState(() => _c = c);
    try {
      await c.initialize();
      c.addListener(() {
        if (mounted) setState(() {});
      });
      await c.play();
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    final ready = c != null && c.value.isInitialized;
    return GestureDetector(
      onTap: _failed ? () => launchUrl(Uri.parse(widget.url)) : _start,
      child: Container(
        color: Colors.black,
        child: AspectRatio(
          aspectRatio: ready ? c.value.aspectRatio.clamp(0.56, 1.8) : 16 / 9,
          child: Stack(alignment: Alignment.center, children: [
            if (ready) VideoPlayer(c),
            if (c != null && !ready && !_failed) const CircularProgressIndicator(color: Colors.white),
            if (!ready || !c.value.isPlaying)
              Icon(_failed ? Icons.open_in_new : Icons.play_circle_fill, size: 64, color: Colors.white),
            if (ready)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: VideoProgressIndicator(c, allowScrubbing: true, colors: const VideoProgressColors(playedColor: AppColors.primary)),
              ),
          ]),
        ),
      ),
    );
  }
}

/// One post with its comments.
class PostScreen extends StatefulWidget {
  final int postId;
  final Post? initial;
  const PostScreen({super.key, required this.postId, this.initial});
  @override
  State<PostScreen> createState() => _PostScreenState();
}

class _PostScreenState extends State<PostScreen> {
  late Post? _post = widget.initial;
  List<PostComment> _comments = [];
  bool _loading = true, _sending = false, _asBrand = false;
  final _text = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
    Social.refreshAdmin().then((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final r = await Future.wait([Social.post(widget.postId), Social.comments(widget.postId)]);
      if (!mounted) return;
      setState(() {
        final fresh = r[0] as Post?;
        if (fresh != null && _post != null) {
          _post!
            ..likeCount = fresh.likeCount
            ..commentCount = fresh.commentCount
            ..liked = fresh.liked;
        } else {
          _post = fresh;
        }
        _comments = r[1] as List<PostComment>;
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        showSnack(context, context.tr(Repo.errorKey(e)));
      }
    }
  }

  Future<void> _send() async {
    final t = _text.text.trim();
    if (t.isEmpty || _sending) return;
    if (!await requireAuth(context) || !mounted) return;
    setState(() => _sending = true);
    try {
      await Social.addComment(widget.postId, t, asBrand: _asBrand);
      _text.clear();
      _post?.commentCount++;
      await _load();
    } catch (e) {
      if (mounted) showSnack(context, context.tr(Repo.errorKey(e)));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _removeComment(PostComment c) async {
    if (!await _confirm(context, context.tr('deleteCommentAsk'))) return;
    try {
      await Social.removeComment(c.id);
      _post?.commentCount--;
      await _load();
    } catch (e) {
      if (mounted) showSnack(context, context.tr(Repo.errorKey(e)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = _post;
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('post'))),
      body: Column(children: [
        Expanded(
          child: p == null
              ? Center(child: _loading ? const CircularProgressIndicator() : Text(context.tr('postGone')))
              : ListView(padding: const EdgeInsets.all(10), children: [
                  PostCard(post: p, full: true, onChanged: () => setState(() {})),
                  if (_loading) const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator())),
                  if (!_loading && _comments.isEmpty)
                    Padding(padding: const EdgeInsets.all(20), child: Center(child: Text(context.tr('firstComment')))),
                  for (final c in _comments)
                    ListTile(
                      leading: AuthorAvatar(url: c.authorAvatar, brand: c.asBrand, radius: 18),
                      title: Row(children: [
                        Flexible(
                          child: Text(c.asBrand ? context.tr('appName') : c.authorName ?? context.tr('user'),
                              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                        ),
                        if (c.asBrand) ...[
                          const SizedBox(width: 4),
                          const Icon(Icons.verified, size: 14, color: Color(0xFF1971C2)),
                        ],
                      ]),
                      subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(c.body, style: TextStyle(fontSize: 14.5, color: Theme.of(context).colorScheme.onSurface, height: 1.4)),
                        Text(context.timeAgo(c.createdAt), style: const TextStyle(fontSize: 11)),
                      ]),
                      onLongPress: (c.userId == myId || p.userId == myId || Social.isAdmin) ? () => _removeComment(c) : null,
                    ),
                ]),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 4, 10, 8),
            child: Row(children: [
              if (Social.isAdmin)
                IconButton(
                  tooltip: context.tr('asBrand'),
                  onPressed: () => setState(() => _asBrand = !_asBrand),
                  icon: Icon(Icons.verified, color: _asBrand ? AppColors.primary : Colors.grey),
                ),
              Expanded(
                child: TextField(
                  controller: _text,
                  maxLength: 1000,
                  minLines: 1,
                  maxLines: 4,
                  decoration: InputDecoration(hintText: context.tr('writeComment'), counterText: '', isDense: true),
                  onSubmitted: (_) => _send(),
                ),
              ),
              const SizedBox(width: 6),
              IconButton.filled(
                onPressed: _sending ? null : _send,
                icon: _sending
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.send),
              ),
            ]),
          ),
        ),
      ]),
    );
  }
}

/// Write a post: section, text, up to 4 photos or one clip (60 s / 25 MB), or a link.
class ComposePostScreen extends StatefulWidget {
  final String section;
  const ComposePostScreen({super.key, required this.section});
  @override
  State<ComposePostScreen> createState() => _ComposePostScreenState();
}

class _ComposePostScreenState extends State<ComposePostScreen> {
  late String _section = socialSections.any((x) => x.key == widget.section && (!x.adminOnly || Social.isAdmin))
      ? widget.section
      : 'general';
  final _text = TextEditingController();
  final _photos = <Uint8List>[];
  Uint8List? _video;
  String _videoExt = 'mp4';
  bool _busy = false, _asBrand = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _pickPhotos() async {
    final files = await ImagePicker().pickMultiImage(maxWidth: 1600, maxHeight: 1600, imageQuality: 75, limit: 4);
    final room = 4 - _photos.length;
    for (final f in files.take(room)) {
      _photos.add(await f.readAsBytes());
    }
    if (mounted) setState(() => _video = null);
  }

  Future<void> _pickVideo() async {
    final f = await ImagePicker().pickVideo(source: ImageSource.gallery, maxDuration: const Duration(seconds: 60));
    if (f == null) return;
    final bytes = await f.readAsBytes();
    if (bytes.length > 25 * 1024 * 1024) {
      if (mounted) showSnack(context, context.tr('videoTooBig'));
      return;
    }
    final name = f.name.toLowerCase();
    _videoExt = name.endsWith('.mov') ? 'mov' : name.endsWith('.webm') ? 'webm' : name.endsWith('.3gp') ? '3gp' : 'mp4';
    if (mounted) {
      setState(() {
        _video = bytes;
        _photos.clear();
      });
    }
  }

  Future<void> _post() async {
    final body = _text.text.trim();
    if (body.isEmpty && _photos.isEmpty && _video == null) {
      showSnack(context, context.tr('postEmpty'));
      return;
    }
    setState(() => _busy = true);
    try {
      final urls = await Future.wait(_photos.map((b) => Social.upload(b, 'image/jpeg', 'jpg')));
      String? video;
      if (_video != null) {
        final type = switch (_videoExt) { 'mov' => 'video/quicktime', 'webm' => 'video/webm', '3gp' => 'video/3gpp', _ => 'video/mp4' };
        video = await Social.upload(_video!, type, _videoExt);
      }
      await Social.createPost(
          section: _section, body: body, images: urls, videoUrl: video, linkUrl: Social.firstLink(body), asBrand: _asBrand);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) showSnack(context, context.tr(Repo.errorKey(e)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('newPost')),
        actions: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(72, 40)),
              onPressed: _busy ? null : _post,
              child: _busy
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : Text(context.tr('postPublish')),
            ),
          ),
        ],
      ),
      body: ListView(padding: const EdgeInsets.all(14), children: [
        Text(context.tr('postSection'), style: const TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final s in socialSections.where((x) => !x.adminOnly || Social.isAdmin))
            sectionChip(context, s, _section == s.key, () => setState(() => _section = s.key)),
        ]),
        if (Social.isAdmin)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _asBrand,
            onChanged: (v) => setState(() => _asBrand = v),
            secondary: const Icon(Icons.verified, color: AppColors.primary),
            title: Text(context.tr('asBrand')),
          ),
        const SizedBox(height: 14),
        TextField(
          controller: _text,
          maxLength: 3000,
          minLines: 5,
          maxLines: 12,
          decoration: InputDecoration(hintText: context.tr('postHint'), border: const OutlineInputBorder()),
        ),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: _busy || _photos.length >= 4 ? null : _pickPhotos,
              icon: const Icon(Icons.photo_library_outlined),
              label: Text(context.tr('postAddPhotos'), maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: OutlinedButton.icon(
              onPressed: _busy ? null : _pickVideo,
              icon: const Icon(Icons.videocam_outlined),
              label: Text(context.tr('addVideo'), maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
          ),
        ]),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: _busy ? null : _post,
          icon: _busy
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
              : const Icon(Icons.send),
          label: Text(context.tr('postPublish')),
        ),
        const SizedBox(height: 6),
        Text(context.tr('postMediaHint'), style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant)),
        const SizedBox(height: 10),
        if (_photos.isNotEmpty)
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (var i = 0; i < _photos.length; i++)
              Stack(children: [
                ClipRRect(borderRadius: BorderRadius.circular(10), child: Image.memory(_photos[i], width: 96, height: 96, fit: BoxFit.cover)),
                Positioned(
                  top: 2,
                  right: 2,
                  child: InkWell(
                    onTap: () => setState(() => _photos.removeAt(i)),
                    child: const CircleAvatar(radius: 12, backgroundColor: Colors.black54, child: Icon(Icons.close, size: 14, color: Colors.white)),
                  ),
                ),
              ]),
          ]),
        if (_video != null)
          ListTile(
            leading: const Icon(Icons.movie_outlined, color: AppColors.primary),
            title: Text(context.tr('videoReady', args: {'mb': (_video!.length / 1048576).toStringAsFixed(1)})),
            trailing: IconButton(icon: const Icon(Icons.close), onPressed: () => setState(() => _video = null)),
          ),
        const SizedBox(height: 12),
        Text(context.tr('communityRules'), style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant, height: 1.5)),
      ]),
    );
  }
}

/// A person's photo, or the Qetaatak logo for team posts.
class AuthorAvatar extends StatelessWidget {
  final String? url;
  final bool brand;
  final double radius;
  const AuthorAvatar({super.key, this.url, this.brand = false, this.radius = 20});
  @override
  Widget build(BuildContext context) {
    if (brand) {
      return CircleAvatar(
        radius: radius,
        backgroundColor: Colors.white,
        child: ClipOval(child: Image.asset('assets/brand/logo.png', width: radius * 2, height: radius * 2)),
      );
    }
    return CircleAvatar(
      radius: radius,
      backgroundColor: AppColors.primary.withValues(alpha: 0.12),
      backgroundImage: url == null ? null : NetworkImage(url!),
      child: url == null ? Icon(Icons.person, color: AppColors.primary, size: radius) : null,
    );
  }
}

/// Home card: the community with its newest posts sliding by.
class CommunityHomeCard extends StatefulWidget {
  const CommunityHomeCard({super.key});
  @override
  State<CommunityHomeCard> createState() => _CommunityHomeCardState();
}

class _CommunityHomeCardState extends State<CommunityHomeCard> {
  List<Post> _posts = const [];
  final _page = PageController();
  Timer? _timer;
  int _i = 0;

  @override
  void initState() {
    super.initState();
    Social.loadSections();
    Social.feed(limit: 6).then((p) {
      if (!mounted) return;
      setState(() => _posts = p);
      _timer = Timer.periodic(const Duration(seconds: 4), (_) {
        if (!mounted || _posts.length < 2 || !_page.hasClients) return;
        _i = (_i + 1) % _posts.length;
        _page.animateToPage(_i, duration: const Duration(milliseconds: 450), curve: Curves.easeInOut);
      });
    }).catchError((_) {});
  }

  @override
  void dispose() {
    _timer?.cancel();
    _page.dispose();
    super.dispose();
  }

  void _openAll() => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const CommunityScreen()));

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        ListTile(
          onTap: _openAll,
          leading: const CircleAvatar(backgroundColor: Color(0xFFE7F5FF), child: Icon(Icons.forum_outlined, color: Color(0xFF1971C2))),
          title: Text(context.tr('community'), style: const TextStyle(fontWeight: FontWeight.w800)),
          subtitle: Text(context.tr('communityTagline'), maxLines: 1, overflow: TextOverflow.ellipsis),
          trailing: const Icon(Icons.chevron_left),
        ),
        if (_posts.isNotEmpty)
          SizedBox(
            height: 74,
            child: PageView.builder(
              controller: _page,
              itemCount: _posts.length,
              onPageChanged: (i) => _i = i,
              itemBuilder: (context, i) {
                final p = _posts[i];
                final text = postText(context, p).isNotEmpty
                    ? postText(context, p).replaceAll('\n', ' ')
                    : p.videoUrl != null
                        ? '🎬 ${context.tr('addVideo')}'
                        : '📷';
                return InkWell(
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => PostScreen(postId: p.id, initial: p))),
                  child: Container(
                    margin: const EdgeInsets.fromLTRB(12, 0, 12, 10),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(color: cs.surfaceContainerHighest.withValues(alpha: 0.6), borderRadius: BorderRadius.circular(12)),
                    child: Row(children: [
                      AuthorAvatar(url: p.authorAvatar, brand: p.asBrand, radius: 18),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                          Text('${p.asBrand ? context.tr('appName') : p.authorName ?? context.tr('user')} · ${sectionName(context, p.section)}',
                              maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5)),
                          Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant)),
                        ]),
                      ),
                      if (p.images.isNotEmpty) ...[
                        const SizedBox(width: 8),
                        ClipRRect(borderRadius: BorderRadius.circular(8), child: SizedBox(width: 44, height: 44, child: NetImage(p.images.first))),
                      ],
                      const SizedBox(width: 6),
                      Text('❤️ ${p.likeCount}  💬 ${p.commentCount}', style: const TextStyle(fontSize: 11)),
                    ]),
                  ),
                );
              },
            ),
          ),
      ]),
    );
  }
}


/// Admin: add a community section with its picture.
Future<bool> adminSectionDialog(BuildContext context) async {
  final ar = TextEditingController(), en = TextEditingController(), emoji = TextEditingController(text: '💬');
  Uint8List? photo;
  var adminOnly = false, busy = false;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => AlertDialog(
        title: Text(ctx.tr('adminNewSection')),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            GestureDetector(
              onTap: () async {
                final f = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 600, maxHeight: 600, imageQuality: 80);
                if (f != null) {
                  final b = await f.readAsBytes();
                  set(() => photo = b);
                }
              },
              child: CircleAvatar(
                radius: 40,
                backgroundColor: AppColors.primary.withValues(alpha: 0.12),
                backgroundImage: photo == null ? null : MemoryImage(photo!),
                child: photo == null ? const Icon(Icons.add_a_photo_outlined, color: AppColors.primary) : null,
              ),
            ),
            const SizedBox(height: 10),
            TextField(controller: ar, decoration: InputDecoration(labelText: ctx.tr('nameArabic'))),
            TextField(controller: en, decoration: InputDecoration(labelText: ctx.tr('nameEnglish'))),
            TextField(controller: emoji, decoration: const InputDecoration(labelText: 'Emoji')),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: adminOnly,
              onChanged: (v) => set(() => adminOnly = v),
              title: Text(ctx.tr('adminOnlyPosts')),
            ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(ctx.tr('cancel'))),
          TextButton(
            onPressed: busy
                ? null
                : () async {
                    if (ar.text.trim().isEmpty) return;
                    set(() => busy = true);
                    try {
                      final img = photo == null ? null : await Social.upload(photo!, 'image/jpeg', 'jpg');
                      var key = en.text.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_').replaceAll(RegExp(r'^_+|_+$'), '');
                      if (key.length < 2) key = 's${DateTime.now().millisecondsSinceEpoch % 100000000}';
                      if (key.length > 30) key = key.substring(0, 30);
                      await Social.saveSection(
                          key: key, nameAr: ar.text.trim(), nameEn: en.text.trim(), emoji: emoji.text.trim(), image: img, adminOnly: adminOnly);
                      if (ctx.mounted) Navigator.pop(ctx, true);
                    } catch (e) {
                      set(() => busy = false);
                      if (ctx.mounted) showSnack(ctx, ctx.tr(Repo.errorKey(e)));
                    }
                  },
            child: Text(ctx.tr('save')),
          ),
        ],
      ),
    ),
  );
  return ok == true;
}

/// Admin: add a new app feature (shown in the guide and announced to everyone).
Future<bool> adminFeatureDialog(BuildContext context) async {
  final emoji = TextEditingController(text: '✨'),
      tAr = TextEditingController(),
      tEn = TextEditingController(),
      bAr = TextEditingController(),
      bEn = TextEditingController();
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(ctx.tr('adminNewFeature')),
      content: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(ctx.tr('adminNewFeatureHint'), style: const TextStyle(fontSize: 12)),
          TextField(controller: emoji, decoration: const InputDecoration(labelText: 'Emoji')),
          TextField(controller: tAr, decoration: InputDecoration(labelText: ctx.tr('titleArabic'))),
          TextField(controller: bAr, minLines: 2, maxLines: 5, decoration: InputDecoration(labelText: ctx.tr('textArabic'))),
          TextField(controller: tEn, decoration: InputDecoration(labelText: ctx.tr('titleEnglish'))),
          TextField(controller: bEn, minLines: 2, maxLines: 5, decoration: InputDecoration(labelText: ctx.tr('textEnglish'))),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(ctx.tr('cancel'))),
        TextButton(
          onPressed: () async {
            if (tAr.text.trim().isEmpty || bAr.text.trim().isEmpty) return;
            try {
              await Social.addFeature(emoji.text.trim(), tAr.text.trim(), tEn.text.trim(), bAr.text.trim(), bEn.text.trim());
              if (ctx.mounted) Navigator.pop(ctx, true);
            } catch (e) {
              if (ctx.mounted) showSnack(ctx, ctx.tr(Repo.errorKey(e)));
            }
          },
          child: Text(ctx.tr('adminPublishFeature')),
        ),
      ],
    ),
  );
  return ok == true;
}
