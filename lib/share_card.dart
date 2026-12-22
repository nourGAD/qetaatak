import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import 'l10n/strings.dart';
import 'share.dart';
import 'theme.dart';
import 'widgets.dart';

/// What goes on a shareable picture: a listing (photo, title, price) or a store (logo, name, bio).
class ShareCardData {
  final String title, link;
  final String? subtitle, price, imageUrl, badge;
  const ShareCardData({required this.title, required this.link, this.subtitle, this.price, this.imageUrl, this.badge});
}

/// Opens a preview of a branded picture (photo, price, QR code) with "share as picture" and "share link".
Future<void> showShareCard(BuildContext context, ShareCardData data, {VoidCallback? onShared}) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _ShareCardSheet(data: data, onShared: onShared),
  );
}

class _ShareCardSheet extends StatefulWidget {
  final ShareCardData data;
  final VoidCallback? onShared;
  const _ShareCardSheet({required this.data, this.onShared});
  @override
  State<_ShareCardSheet> createState() => _ShareCardSheetState();
}

class _ShareCardSheetState extends State<_ShareCardSheet> {
  final _key = GlobalKey();
  bool _busy = false;

  String get _text => [widget.data.title, if (widget.data.price != null) '💰 ${widget.data.price}', widget.data.link].join('\n');

  Future<void> _shareImage() async {
    setState(() => _busy = true);
    try {
      await Future<void>.delayed(const Duration(milliseconds: 150)); // let the photo finish painting
      final boundary = _key.currentContext!.findRenderObject() as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 3);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      if (bytes == null) throw 'no image';
      await Share.shareXFiles(
        [XFile.fromData(bytes.buffer.asUint8List(), mimeType: 'image/png', name: 'qetaatak.png')],
        text: _text,
      );
      widget.onShared?.call();
    } catch (_) {
      if (mounted) await shareLink(context, widget.data.link, widget.data.title);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _shareLink() async {
    await shareLink(context, widget.data.link, [widget.data.title, if (widget.data.price != null) '💰 ${widget.data.price}'].join('\n'));
    widget.onShared?.call();
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(context.tr('shareCardTitle'),
              style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 12),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 320),
              child: FittedBox(child: RepaintBoundary(key: _key, child: ShareCardView(data: widget.data))),
            ),
          ),
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: _busy ? null : _shareImage,
            icon: _busy
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Icon(Icons.image_outlined),
            label: Text(context.tr('shareAsImage')),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(onPressed: _shareLink, icon: const Icon(Icons.link), label: Text(context.tr('shareLinkOnly'))),
        ]),
      ),
    );
  }
}

/// The picture itself (360×450, saved at 3× = 1080×1350, the size Instagram and Facebook like).
class ShareCardView extends StatelessWidget {
  final ShareCardData data;
  const ShareCardView({super.key, required this.data});

  @override
  Widget build(BuildContext context) {
    final short = data.link.replaceFirst(RegExp(r'^https?://'), '');
    return Material(
      color: Colors.white,
      child: SizedBox(
        width: 360,
        height: 450,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(
            color: AppColors.primary,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            child: Row(children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: Image.asset('assets/brand/logo.png', width: 26, height: 26),
              ),
              const SizedBox(width: 8),
              Text(context.tr('appName'),
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 17)),
              const Spacer(),
              if (data.badge != null)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10)),
                  child: Text(data.badge!,
                      style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.w800, fontSize: 12)),
                ),
            ]),
          ),
          SizedBox(
            height: 220,
            child: data.imageUrl == null
                ? Container(
                    color: const Color(0xFFFFF4E6),
                    child: const Icon(Icons.storefront_outlined, size: 80, color: AppColors.primary),
                  )
                : NetImage(data.imageUrl),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(data.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16, height: 1.3, color: Colors.black87)),
                    if (data.price != null) ...[
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                        decoration: BoxDecoration(color: const Color(0xFFFFF4E6), borderRadius: BorderRadius.circular(10)),
                        child: Text(data.price!,
                            style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18, color: AppColors.primary)),
                      ),
                    ],
                    if (data.subtitle != null) ...[
                      const SizedBox(height: 6),
                      Text(data.subtitle!,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12.5, color: Colors.black54, height: 1.35)),
                    ],
                    const Spacer(),
                    Text(short,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textDirection: TextDirection.ltr,
                        style: const TextStyle(fontSize: 11, color: Colors.black45, fontWeight: FontWeight.w600)),
                  ]),
                ),
                const SizedBox(width: 10),
                Column(children: [
                  QrImageView(data: data.link, size: 92, padding: EdgeInsets.zero, backgroundColor: Colors.white),
                  const SizedBox(height: 4),
                  Text(context.tr('scanToOpen'), style: const TextStyle(fontSize: 10, color: Colors.black54)),
                ]),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}
