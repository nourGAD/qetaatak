import 'dart:async';
import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';

import '../l10n/strings.dart';

/// A finite, bidirectional strip: no duplicate cards or jumps back to the start.
class HomeAutoCarousel extends StatefulWidget {
  final int itemCount;
  final double cardWidth, cardHeight, spacing;
  final IndexedWidgetBuilder itemBuilder;

  const HomeAutoCarousel({super.key, required this.itemCount, required this.cardWidth,
    required this.cardHeight, required this.spacing, required this.itemBuilder});

  @override
  State<HomeAutoCarousel> createState() => _HomeAutoCarouselState();
}

class _HomeAutoCarouselState extends State<HomeAutoCarousel> with WidgetsBindingObserver {
  final _controller = ScrollController();
  final _pointers = <int>{};
  Timer? _timer, _interactionDelay;
  bool _paused = false, _hover = false, _focused = false, _active = true;
  int _direction = 1;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _active = lifecycle == null || lifecycle == AppLifecycleState.resumed;
    _timer = Timer.periodic(const Duration(seconds: 4), (_) => _advance());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _active = state == AppLifecycleState.resumed;
  }

  void _noteInteraction() {
    _interactionDelay?.cancel();
    _interactionDelay = Timer(const Duration(seconds: 6), () {});
  }

  void _advance() {
    if (!mounted || !_active || _paused || _hover || _focused || _pointers.isNotEmpty ||
        (_interactionDelay?.isActive ?? false) || MediaQuery.disableAnimationsOf(context) ||
        !_controller.hasClients) return;
    final position = _controller.position;
    if (!position.hasContentDimensions || position.isScrollingNotifier.value ||
        position.maxScrollExtent <= 1) return;
    if (position.pixels >= position.maxScrollExtent - 1) _direction = -1;
    if (position.pixels <= 1) _direction = 1;
    _move(_direction, automatic: true);
  }

  void _move(int direction, {bool automatic = false}) {
    if (!_controller.hasClients || !_controller.position.hasContentDimensions) return;
    if (!automatic) {
      _noteInteraction();
      _direction = direction;
    }
    final position = _controller.position;
    final target = (position.pixels + direction * (widget.cardWidth + widget.spacing))
      .clamp(0.0, position.maxScrollExtent).toDouble();
    if ((target - position.pixels).abs() <= 1) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.jumpTo(target);
    } else {
      _controller.animateTo(target, duration: const Duration(milliseconds: 480), curve: Curves.easeInOut);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _interactionDelay?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, bounds) {
    if (widget.itemCount == 0) return const SizedBox.shrink();
    final canScroll = widget.itemCount * widget.cardWidth +
      (widget.itemCount - 1) * widget.spacing > bounds.maxWidth + 1;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    return Focus(onFocusChange: (value) => _focused = value, child: MouseRegion(
      onEnter: (_) => _hover = true,
      onExit: (_) => _hover = false,
      child: Column(children: [
        if (canScroll) Row(mainAxisAlignment: MainAxisAlignment.end, children: [
          IconButton(tooltip: context.tr('homeCarouselPrevious'),
            onPressed: () => _move(-1), icon: Icon(rtl ? Icons.chevron_right : Icons.chevron_left)),
          if (!reducedMotion)
            IconButton(tooltip: context.tr(_paused ? 'webResume' : 'webPause'),
              onPressed: () => setState(() => _paused = !_paused),
              icon: Icon(_paused ? Icons.play_arrow : Icons.pause)),
          IconButton(tooltip: context.tr('homeCarouselNext'),
            onPressed: () => _move(1), icon: Icon(rtl ? Icons.chevron_left : Icons.chevron_right)),
        ]),
        Listener(
          onPointerDown: (e) { _pointers.add(e.pointer); _noteInteraction(); },
          onPointerUp: (e) { _pointers.remove(e.pointer); _noteInteraction(); },
          onPointerCancel: (e) { _pointers.remove(e.pointer); _noteInteraction(); },
          onPointerSignal: (_) => _noteInteraction(),
          child: SizedBox(height: widget.cardHeight,
            child: ScrollConfiguration(
              behavior: ScrollConfiguration.of(context).copyWith(dragDevices: {
                ...ScrollConfiguration.of(context).dragDevices, PointerDeviceKind.mouse,
              }),
              child: ListView.separated(controller: _controller, scrollDirection: Axis.horizontal,
                itemCount: widget.itemCount, separatorBuilder: (_, _) => SizedBox(width: widget.spacing),
                itemBuilder: (context, i) => SizedBox(width: widget.cardWidth,
                  child: widget.itemBuilder(context, i))),
            )),
        ),
      ]),
    ));
  });
}
