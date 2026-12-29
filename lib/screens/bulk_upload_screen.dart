import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../config.dart';
import '../external_links.dart';
import '../l10n/strings.dart';
import '../repo.dart';
import '../widgets.dart';

/// Excel bulk upload: download the template, fill it, upload it. The server checks every row first
/// (dry run) and shows what will be posted and which rows have problems; then the seller confirms.
class BulkUploadScreen extends StatefulWidget {
  const BulkUploadScreen({super.key});

  @override
  State<BulkUploadScreen> createState() => _BulkUploadScreenState();
}

class _BulkUploadScreenState extends State<BulkUploadScreen> {
  static const _green = Color(0xFF0F9D58);
  Uint8List? _file;
  String? _fileName;
  Map<String, dynamic>? _check;
  Map<String, dynamic>? _done;
  bool _busy = false;

  String get _templateUrl => '${AppConfig.supabaseUrl}/functions/v1/bulk-listings?template=1';

  Future<void> _pick() async {
    final r = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['xlsx', 'xls', 'csv'], withData: true);
    final f = r?.files.firstOrNull;
    if (f == null || f.bytes == null) return;
    setState(() {
      _file = f.bytes;
      _fileName = f.name;
      _check = null;
      _done = null;
    });
    await _run(dryRun: true);
  }

  Future<void> _run({required bool dryRun}) async {
    if (_file == null) return;
    setState(() => _busy = true);
    try {
      final r = await Repo.bulkListings(base64Encode(_file!), dryRun: dryRun);
      if (!mounted) return;
      setState(() => dryRun ? _check = r : _done = r);
    } catch (e) {
      if (!mounted) return;
      final code = '$e';
      showSnack(context, context.tr(switch (code) {
        'too_many' => 'bulkTooMany',
        'empty' => 'bulkEmpty',
        'bad_file' => 'bulkBadFile',
        'limit' => 'bulkLimit',
        'login' => 'loginRequired',
        _ => 'bulkFailed',
      }));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _reason(BuildContext context, String r) => context.tr(switch (r) {
        'title' => 'bulkBadTitle',
        'category' => 'bulkBadCategory',
        'price' => 'bulkBadPrice',
        'price_phone' => 'pricePhone',
        _ => 'bulkBadSave',
      });

  Widget _step(int n, String title, String sub, Widget action) => Card(
        elevation: 0,
        color: _green.withValues(alpha: 0.06),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            CircleAvatar(radius: 14, backgroundColor: _green, child: Text('$n', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800))),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                Text(sub, style: const TextStyle(fontSize: 12.5)),
                const SizedBox(height: 10),
                Align(alignment: AlignmentDirectional.centerStart, child: action),
              ]),
            ),
          ]),
        ),
      );

  List<Widget> _problems(List problems) => [
        const SizedBox(height: 8),
        Text(context.tr('bulkProblems', args: {'n': '${problems.length}'}), style: const TextStyle(fontWeight: FontWeight.w700, color: Colors.orange)),
        for (final p in problems.take(30))
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text('• ${context.tr('bulkRow', args: {'n': '${p['row']}'})} ${p['title'] ?? ''} — ${_reason(context, '${p['reason']}')}',
                style: const TextStyle(fontSize: 12.5)),
          ),
      ];

  @override
  Widget build(BuildContext context) {
    final check = _check;
    final done = _done;
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('bulkTitle'))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text(context.tr('bulkIntro')),
        const SizedBox(height: 14),
        _step(1, context.tr('bulkStep1'), context.tr('bulkStep1Sub'),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(minimumSize: const Size(0, 40)),
              onPressed: () => openExternalLink(context, _templateUrl),
              icon: const Icon(Icons.download),
              label: Text(context.tr('bulkDownload')),
            )),
        const SizedBox(height: 10),
        _step(2, context.tr('bulkStep2'), context.tr('bulkStep2Sub'), const SizedBox.shrink()),
        const SizedBox(height: 10),
        _step(3, context.tr('bulkStep3'), _fileName ?? context.tr('bulkStep3Sub'),
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: _green, minimumSize: const Size(0, 40)),
              onPressed: _busy ? null : _pick,
              icon: const Icon(Icons.upload_file),
              label: Text(context.tr('bulkChoose')),
            )),
        if (_busy) const Padding(padding: EdgeInsets.all(20), child: Center(child: CircularProgressIndicator())),
        if (!_busy && check != null && done == null) ...[
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(context.tr('bulkReady', args: {'n': '${check['ok']}'}), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                for (final p in (check['preview'] as List? ?? const []))
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text('• ${p['title']} — ${formatPrice(context, (p['price'] as num?) ?? 0)} · ${p['category']}'
                        '${(p['photos'] ?? 0) > 0 ? ' · 📷 ${p['photos']}' : ''}', style: const TextStyle(fontSize: 13)),
                  ),
                if ((check['problems'] as List? ?? const []).isNotEmpty) ..._problems(check['problems'] as List),
                const SizedBox(height: 12),
                if ((check['ok'] as num? ?? 0) > 0)
                  FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: _green, minimumSize: const Size(0, 46)),
                    onPressed: () => _run(dryRun: false),
                    icon: const Icon(Icons.rocket_launch_outlined),
                    label: Text(context.tr('bulkPost', args: {'n': '${check['ok']}'})),
                  ),
              ]),
            ),
          ),
        ],
        if (!_busy && done != null) ...[
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(context.tr('bulkDone', args: {'n': '${done['created']}', 'p': '${done['photos']}'}),
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                const SizedBox(height: 6),
                Text(context.tr('bulkDoneHint')),
                if ((done['problems'] as List? ?? const []).isNotEmpty) ..._problems(done['problems'] as List),
                const SizedBox(height: 12),
                FilledButton(
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
                  onPressed: () => Navigator.pop(context, true),
                  child: Text(context.tr('bulkSeeAds')),
                ),
              ]),
            ),
          ),
        ],
      ]),
    );
  }
}
